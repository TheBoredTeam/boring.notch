//
//  SpotifyAppLibrary.swift
//  BoringNotchXPCHelper
//
//  Reads the playlists the Spotify app keeps on this Mac, so no separate sign-in is needed.
//  Everything is opened read-only. The format is private to Spotify, so anything unexpected is skipped.
//

import Foundation

enum SpotifyAppLibrary {
    /// The signed-in account's playlists in sidebar order, or nil if none could be read.
    static func playlists() -> [HelperPlaylist]? {
        guard let folder = currentLibrary() else { return nil }
        // Spotify tidies its files now and then, so one can vanish between listing and opening.
        for _ in 0..<3 {
            if let database = LevelDBReader(folder: folder) { return playlists(in: database) }
            usleep(100_000)
        }
        return nil
    }

    /// Several accounts may have used this Mac. The one in use has the newest files.
    private static func currentLibrary() -> URL? {
        let users = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Spotify/PersistentCache/Users")
        func contents(_ url: URL) -> [URL] {
            (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        }
        func lastChange(_ folder: URL) -> Date? {
            contents(folder).compactMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }.max()
        }
        return contents(users)
            .map { $0.appendingPathComponent("primary.ldb") }
            .compactMap { folder in lastChange(folder).map { (folder, $0) } }
            .max { $0.1 < $1.1 }?.0
    }

    private static func playlists(in database: LevelDBReader) -> [HelperPlaylist]? {
        let lists = database.values(prefix: Array("!pl#slc#".utf8))
        guard let sidebar = lists.first(where: { String(decoding: $0.key, as: UTF8.self).hasSuffix(":rootlist#") })?.value else { return nil }
        var seen = Set<String>()
        return itemURIs(sidebar)
            .filter { $0.hasPrefix("spotify:playlist:") && seen.insert($0).inserted }
            .map { uri in
                let contents = lists[key("!pl#slc#", uri)]
                let summary = contents.flatMap { Fields($0).message(3) }
                let attributes = database.values(prefix: key("!pl#attr#", uri)).values.first.map(Fields.init)
                let items = contents.map(itemURIs) ?? []
                return HelperPlaylist(
                    uri: uri,
                    name: [summary?.text(1), attributes?.text(1)].compactMap { $0 }.first { !$0.isEmpty },
                    count: attributes?.number(2) ?? (items.isEmpty ? nil : items.count),
                    isEpisodes: items.first?.hasPrefix("spotify:episode:") ?? false,
                    imageURL: ownCover(summary) ?? items.prefix(5).lazy.compactMap { trackCover($0, in: database) }.first)
            }
    }

    private static func itemURIs(_ list: [UInt8]) -> [String] {
        Fields(list).message(5)?.all(3).compactMap { Fields($0).text(1) } ?? []
    }

    private static func ownCover(_ summary: Fields?) -> URL? {
        guard let summary else { return nil }
        if let picture = summary.bytes(3), picture.count == 20 { return imageURL(picture) }
        // Mixes and similar lists give a web address for each size instead.
        let sizes = summary.all(13).map(Fields.init)
        guard let address = (sizes.first { $0.text(1) == "default" } ?? sizes.first)?.text(2),
              let url = URL(string: address), url.scheme == "https" else { return nil }
        return url
    }

    /// A playlist without its own picture shows the album cover of its first song.
    private static func trackCover(_ uri: String, in database: LevelDBReader) -> URL? {
        guard uri.hasPrefix("spotify:track:") else { return nil }
        let prefix = Array("!xmeta#cache#".utf8) + [0x01, 0x2A] + Array("#".utf8)
        guard let details = database.values(prefix: key(prefix, uri)).values.first else { return nil }
        // Album pictures are 20-byte ids: ab67616d, four bytes for the size, then the picture.
        let marker: [UInt8] = [0xAB, 0x67, 0x61, 0x6D, 0x00, 0x00]
        var found: [[UInt8]] = []
        var index = 0
        while index + 20 <= details.count {
            if details[index] == marker[0], Array(details[index..<index + 6]) == marker {
                found.append(Array(details[index..<index + 20]))
                index += 20
            } else {
                index += 1
            }
        }
        let medium = found.first { $0[6] == 0x1E && $0[7] == 0x02 }
        return (medium ?? found.first).flatMap(imageURL)
    }

    private static func imageURL(_ id: [UInt8]) -> URL? {
        URL(string: "https://i.scdn.co/image/" + id.map { String(format: "%02x", $0) }.joined())
    }

    private static func key(_ prefix: String, _ uri: String) -> [UInt8] { key(Array(prefix.utf8), uri) }

    private static func key(_ prefix: [UInt8], _ uri: String) -> [UInt8] {
        prefix + [UInt8(clamping: uri.utf8.count)] + Array(uri.utf8) + Array("#".utf8)
    }
}

// MARK: - Protocol buffer fields

private struct Fields {
    private var numbers: [Int: Int] = [:]
    private var data: [Int: [[UInt8]]] = [:]

    init(_ bytes: [UInt8]) {
        var reader = ByteReader(bytes)
        while !reader.isAtEnd, let tag = reader.varint() {
            let field = tag >> 3
            switch tag & 7 {
            case 0:
                guard let value = reader.varint() else { return }
                numbers[field] = value
            case 1: guard reader.take(8) != nil else { return }
            case 2:
                guard let value = reader.prefixed() else { return }
                data[field, default: []].append(value)
            case 5: guard reader.take(4) != nil else { return }
            default: return
            }
        }
    }

    func number(_ field: Int) -> Int? { numbers[field] }
    func all(_ field: Int) -> [[UInt8]] { data[field] ?? [] }
    func bytes(_ field: Int) -> [UInt8]? { data[field]?.first }
    func text(_ field: Int) -> String? { bytes(field).flatMap { String(bytes: $0, encoding: .utf8) } }
    func message(_ field: Int) -> Fields? { bytes(field).map(Fields.init) }
}
