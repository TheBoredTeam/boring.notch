import Foundation
import os

public struct Reciter: Identifiable, Equatable, Sendable, Decodable {
    public let id: String
    public let name: LocalizedPair
    public let aliases: [String]
    let audio: URL
    let lengths: [Int]
    let withoutVerses: Set<Int>

    public func audioURL(surah: Int) -> URL {
        audio.appending(path: String(format: "%03d.mp3", surah))
    }

    public func length(ofSurah surah: Int) -> TimeInterval {
        lengths.indices.contains(surah - 1) ? seconds(lengths[surah - 1]) : 0
    }

    func isLength(_ length: TimeInterval, ofSurah surah: Int) -> Bool {
        lengths.indices.contains(surah - 1) && abs(length - self.length(ofSurah: surah)) <= 1
    }

    func hasVerses(inSurah surah: Int) -> Bool {
        lengths.indices.contains(surah - 1) && !withoutVerses.contains(surah)
    }
}

public struct TimedVerse: Equatable, Sendable {
    public let verse: Int
    public let start, end: TimeInterval
}

public enum Recitations {
    private typealias Timings = [[TimedVerse]?]

    public static let reciters: [Reciter] = bundledContent("recitations")

    private static let timings = OSAllocatedUnfairLock<[Reciter.ID: Timings]>(initialState: [:])

    public static func timing(reciter: Reciter.ID, surah: Int) -> [TimedVerse]? {
        guard reciters.first(where: { $0.id == reciter })?.lengths.indices.contains(surah - 1) == true else {
            return nil
        }
        return timings.withLock { loaded in
            if let known = loaded[reciter] { return known[surah - 1] }
            let read = readTimings(of: reciter)
            loaded[reciter] = read
            return read[surah - 1]
        }
    }

    static func timingFile(of reciter: Reciter.ID) -> String {
        "timing-" + reciter.replacingOccurrences(of: "/", with: "-")
    }

    private static func readTimings(of reciter: Reciter.ID) -> Timings {
        let surahs: [[[Int]]?] = bundledContent(timingFile(of: reciter))
        return surahs.map { entries in
            entries?.map { TimedVerse(verse: $0[0], start: seconds($0[1]), end: seconds($0[2])) }
        }
    }
}

private func seconds(_ milliseconds: Int) -> TimeInterval {
    TimeInterval(milliseconds) / 1000
}
