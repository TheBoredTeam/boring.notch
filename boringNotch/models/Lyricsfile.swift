//
//  Lyricsfile.swift
//  boringNotch
//

import Foundation

/// Parser for the "lyricsfile" YAML that LRCLIB sends with word timing.
///
/// Only the shape LRCLIB produces is understood. Anything else is rejected,
/// so the caller falls back to the LRC lyrics instead of guessing.
enum Lyricsfile {
    struct Word: Hashable {
        let text: String
        /// Seconds from the start of the song.
        let start: Double
        let end: Double
    }

    struct Line: Hashable {
        let text: String
        let start: Double
        /// Empty when the line has no usable word timing.
        let words: [Word]
    }

    private struct RawEntry {
        var text: String?
        var start: Double?
        var end: Double?

        /// False for a key or value that does not belong to the format.
        mutating func set(_ key: Substring, to value: Substring) -> Bool {
            switch key {
            case "text":
                text = Lyricsfile.scalar(value)
                return text != nil
            case "start_ms", "end_ms":
                guard let milliseconds = Int(value), milliseconds >= 0 else { return false }
                if key == "start_ms" {
                    start = Double(milliseconds) / 1000
                } else {
                    end = Double(milliseconds) / 1000
                }
                return true
            default:
                return false
            }
        }
    }

    private struct RawLine {
        var entry = RawEntry()
        var words: [RawEntry] = []
        var hasWordList = false
    }

    /// Nil when the text is not a well formed version 1.0 lyricsfile.
    static func parse(_ yaml: String) -> [Line]? {
        var rawLines: [RawLine] = []
        var section: Substring = ""
        var isSupportedVersion = false
        var songDuration: Double?

        for row in yaml.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n") {
            let indent = row.prefix { $0 == " " }.count
            var content = row.dropFirst(indent)
            let isItem = content.hasPrefix("- ")

            if indent == 0 && !isItem {
                guard let (key, value) = keyAndValue(content) else { return nil }
                section = key
                if key == "version" {
                    isSupportedVersion = scalar(value) == "1.0"
                } else if key == "lines" && !(value.isEmpty || value == "[]") {
                    return nil
                }
                continue
            }

            if section == "metadata" {
                if let (key, value) = keyAndValue(content), key == "duration_ms" {
                    songDuration = Double(value).map { $0 / 1000 }
                }
                continue
            }
            guard section == "lines" else { continue }

            if isItem {
                content = content.dropFirst(2)
            }
            guard let (key, value) = keyAndValue(content) else { return nil }

            switch (indent, isItem) {
            case (0, true):
                rawLines.append(RawLine())
                fallthrough
            case (2, false):
                guard !rawLines.isEmpty else { return nil }
                if key == "words" {
                    guard value.isEmpty || value == "[]" else { return nil }
                    rawLines[rawLines.count - 1].hasWordList = true
                } else if !rawLines[rawLines.count - 1].entry.set(key, to: value) {
                    return nil
                }
            case (2, true), (4, false):
                guard rawLines.last?.hasWordList == true else { return nil }
                if isItem {
                    rawLines[rawLines.count - 1].words.append(RawEntry())
                }
                let index = rawLines[rawLines.count - 1].words.count - 1
                guard index >= 0, rawLines[rawLines.count - 1].words[index].set(key, to: value) else { return nil }
            default:
                return nil
            }
        }

        guard isSupportedVersion else { return nil }

        var lines: [Line] = []
        for raw in rawLines {
            guard let text = raw.entry.text, let start = raw.entry.start,
                  raw.words.allSatisfy({ $0.text != nil && $0.start != nil })
            else {
                return nil
            }
            lines.append(Line(
                text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                start: start,
                words: words(of: raw, songDuration: songDuration)
            ))
        }
        return lines
    }

    /// The words of a line, or none when their times make no sense.
    private static func words(of line: RawLine, songDuration: Double?) -> [Word] {
        var words: [Word] = []
        for (index, raw) in line.words.enumerated() {
            let next = index + 1 < line.words.count ? line.words[index + 1].start : nil
            guard let text = raw.text, let start = raw.start,
                  let end = raw.end ?? next ?? line.entry.end,
                  end >= start,
                  start >= words.last?.start ?? 0,
                  start <= songDuration ?? .infinity
            else {
                return []
            }
            words.append(Word(text: text, start: start, end: end))
        }
        return words
    }

    private static func keyAndValue(_ content: Substring) -> (Substring, Substring)? {
        guard let colon = content.firstIndex(of: ":") else { return nil }
        let rest = content[content.index(after: colon)...]
        guard rest.isEmpty || rest.first == " " else { return nil }
        return (content[..<colon], Substring(rest.trimmingCharacters(in: .whitespaces)))
    }

    /// A double quoted, single quoted or plain YAML scalar on one line.
    private static func scalar(_ value: Substring) -> String? {
        switch value.first {
        case "\"":
            return doubleQuoted(value.dropFirst())
        case "'":
            guard value.count >= 2, value.last == "'" else { return nil }
            let parts = value.dropFirst().dropLast().components(separatedBy: "''")
            guard !parts.contains(where: { $0.contains("'") }) else { return nil }
            return parts.joined(separator: "'")
        case let first?:
            // These start other YAML constructs, or a comment or mapping inside a plain scalar.
            guard !"[]{}&*!|>%@`#,".contains(first),
                  !["- ", "? ", ": "].contains(where: value.hasPrefix),
                  !value.contains(": "), !value.contains(" #")
            else {
                return nil
            }
            return String(value)
        case nil:
            return nil
        }
    }

    /// `value` starts after the opening quote.
    private static func doubleQuoted(_ value: Substring) -> String? {
        var result = ""
        var rest = value
        while let character = rest.popFirst() {
            if character == "\"" {
                return rest.isEmpty ? result : nil
            }
            guard character == "\\" else {
                result.append(character)
                continue
            }
            guard let escape = rest.popFirst() else { return nil }
            switch escape {
            case "\"", "\\", "/":
                result.append(escape)
            case "n":
                result.append("\n")
            case "t":
                result.append("\t")
            case "x", "u", "U":
                let length = escape == "x" ? 2 : escape == "u" ? 4 : 8
                let digits = rest.prefix(length)
                guard digits.count == length,
                      let code = UInt32(digits, radix: 16),
                      let scalar = Unicode.Scalar(code)
                else {
                    return nil
                }
                result.unicodeScalars.append(scalar)
                rest = rest.dropFirst(length)
            default:
                return nil
            }
        }
        return nil
    }
}
