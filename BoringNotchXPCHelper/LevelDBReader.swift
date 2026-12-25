//
//  LevelDBReader.swift
//  BoringNotchXPCHelper
//
//  Looks up keys in a LevelDB folder that another app has open, without locking or changing it.
//  https://github.com/google/leveldb/blob/main/doc/table_format.md
//

import Foundation

struct ByteReader {
    private let bytes: [UInt8]
    private(set) var position: Int
    private let end: Int

    init(_ bytes: [UInt8], from start: Int = 0, to end: Int? = nil) {
        self.bytes = bytes
        self.end = min(max(end ?? bytes.count, 0), bytes.count)
        position = min(max(start, 0), self.end)
    }

    var isAtEnd: Bool { position >= end }

    mutating func byte() -> UInt8? {
        guard position < end else { return nil }
        defer { position += 1 }
        return bytes[position]
    }

    mutating func varint() -> Int? {
        var value: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 64, by: 7) {
            guard let next = byte() else { return nil }
            value |= UInt64(next & 0x7F) << shift
            if next < 0x80 { return Int(truncatingIfNeeded: value) }
        }
        return nil
    }

    mutating func take(_ count: Int) -> [UInt8]? {
        guard count >= 0, count <= end - position else { return nil }
        defer { position += count }
        return Array(bytes[position..<position + count])
    }

    mutating func prefixed() -> [UInt8]? { varint().flatMap { take($0) } }

    mutating func littleEndian(_ count: Int) -> UInt64? {
        take(count)?.reversed().reduce(0) { $0 << 8 | UInt64($1) }
    }
}

final class LevelDBReader {
    private struct Entry {
        let key: [UInt8]
        let sequence: UInt64
        /// nil when the key was deleted.
        let value: [UInt8]?
    }

    private struct Table {
        let file: Data
        /// Each block's last key, and where the block is.
        let index: [(lastKey: [UInt8], offset: Int, size: Int)]
    }

    private var tables: [Table] = []
    private var recent: [Entry] = []

    /// Fails if a file disappears while opening, in which case it's worth trying again.
    init?(folder: URL) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
        for name in names {
            let isTable = name.hasSuffix(".ldb"), isLog = name.hasSuffix(".log")
            guard isTable || isLog else { continue }
            guard let file = try? Data(contentsOf: folder.appendingPathComponent(name), options: isTable ? .alwaysMapped : []) else { return nil }
            if isTable {
                guard let table = Self.table(file) else { continue }
                tables.append(table)
            } else {
                recent += Self.logEntries([UInt8](file))
            }
        }
        if tables.isEmpty && recent.isEmpty { return nil }
    }

    /// The current value of every key that starts with `prefix`.
    func values(prefix: [UInt8]) -> [[UInt8]: [UInt8]] {
        var newest: [[UInt8]: Entry] = [:]
        func consider(_ entry: Entry) {
            guard entry.key.starts(with: prefix) else { return }
            if let known = newest[entry.key], known.sequence >= entry.sequence { return }
            newest[entry.key] = entry
        }
        recent.forEach(consider)
        for table in tables {
            for block in table.index where !block.lastKey.lexicographicallyPrecedes(prefix) {
                Self.block(table.file, block.offset, block.size).map(Self.entries)?.compactMap(Self.entry).forEach(consider)
                // Keys are sorted, so once a block ends past the prefix, no later one can match.
                if !block.lastKey.starts(with: prefix) { break }
            }
        }
        return newest.compactMapValues(\.value)
    }

    // MARK: - Tables

    private static func table(_ file: Data) -> Table? {
        guard file.count > 48 else { return nil }
        var footer = ByteReader([UInt8](file.suffix(48)))
        guard footer.varint() != nil, footer.varint() != nil, let offset = footer.varint(), let size = footer.varint(),
              let index = block(file, offset, size) else { return nil }
        return Table(file: file, index: entries(index).compactMap { key, handle in
            var handle = ByteReader(handle)
            guard key.count >= 8, let offset = handle.varint(), let size = handle.varint() else { return nil }
            return (Array(key.dropLast(8)), offset, size)
        })
    }

    private static func block(_ file: Data, _ offset: Int, _ size: Int) -> [UInt8]? {
        guard offset >= 0, size >= 0, offset < file.count, size < file.count - offset else { return nil }
        let start = file.startIndex + offset
        let bytes = [UInt8](file[start..<start + size])
        switch file[start + size] {
        case 0: return bytes
        case 1: return uncompress(bytes)
        default: return nil
        }
    }

    private static func entries(_ block: [UInt8]) -> [(key: [UInt8], value: [UInt8])] {
        var tail = ByteReader(block, from: block.count - 4)
        guard block.count >= 4, let restarts = tail.littleEndian(4), restarts < block.count / 4 else { return [] }
        var reader = ByteReader(block, to: block.count - 4 - 4 * Int(restarts))
        var found: [(key: [UInt8], value: [UInt8])] = []
        var key: [UInt8] = []
        while !reader.isAtEnd {
            guard let shared = reader.varint(), let unshared = reader.varint(), let length = reader.varint(),
                  shared >= 0, shared <= key.count, let rest = reader.take(unshared), let value = reader.take(length) else { break }
            key = key.prefix(shared) + rest
            found.append((key, value))
        }
        return found
    }

    /// The last eight bytes of a stored key say when it was written and whether that was a deletion.
    private static func entry(_ stored: (key: [UInt8], value: [UInt8])) -> Entry? {
        guard stored.key.count >= 8 else { return nil }
        let tag = stored.key.suffix(8).reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return Entry(key: Array(stored.key.dropLast(8)), sequence: tag >> 8, value: tag & 0xFF == 1 ? stored.value : nil)
    }

    /// https://github.com/google/snappy/blob/main/format_description.txt
    private static func uncompress(_ bytes: [UInt8]) -> [UInt8]? {
        var reader = ByteReader(bytes)
        guard let size = reader.varint(), size >= 0, size <= 64 << 20 else { return nil }
        var output: [UInt8] = []
        output.reserveCapacity(size)
        while !reader.isAtEnd {
            guard let tag = reader.byte().map(Int.init) else { return nil }
            var length = tag >> 2 + 1
            let distance: Int
            switch tag & 3 {
            case 0:
                if length > 60 {
                    guard let long = reader.littleEndian(length - 60) else { return nil }
                    length = Int(long) + 1
                }
                guard let literal = reader.take(length) else { return nil }
                output += literal
                continue
            case 1:
                guard let low = reader.byte() else { return nil }
                length = (tag >> 2) & 7 + 4
                distance = (tag >> 5) << 8 | Int(low)
            case let kind:
                guard let value = reader.littleEndian(kind == 2 ? 2 : 4) else { return nil }
                distance = Int(value)
            }
            guard distance > 0, distance <= output.count, output.count + length <= size else { return nil }
            for _ in 0..<length { output.append(output[output.count - distance]) }
        }
        return output.count == size ? output : nil
    }

    // MARK: - Log of recent changes

    private static func logEntries(_ file: [UInt8]) -> [Entry] {
        let blockSize = 32768
        var found: [Entry] = []
        var record: [UInt8] = []
        var position = 0
        while position + 7 <= file.count {
            let left = blockSize - position % blockSize
            if left < 7 { position += left; continue }
            var header = ByteReader(file, from: position + 4)
            guard let length = header.littleEndian(2), let kind = header.byte() else { break }
            if kind == 0 { position += left; continue }
            // The app may be halfway through writing the last record.
            guard let piece = header.take(Int(length)) else { break }
            position += 7 + piece.count
            record = kind == 1 || kind == 2 ? piece : record + piece
            if kind == 1 || kind == 4 { found += batch(record) }
        }
        return found
    }

    private static func batch(_ record: [UInt8]) -> [Entry] {
        var reader = ByteReader(record)
        guard let first = reader.littleEndian(8), let count = reader.littleEndian(4) else { return [] }
        var found: [Entry] = []
        for index in 0..<count {
            guard let kind = reader.byte(), let key = reader.prefixed() else { break }
            var value: [UInt8]?
            if kind == 1 {
                guard let stored = reader.prefixed() else { break }
                value = stored
            }
            found.append(Entry(key: key, sequence: first &+ index, value: value))
        }
        return found
    }
}
