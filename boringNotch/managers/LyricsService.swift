//
//  LyricsService.swift
//  boringNotch
//
//  Extracted from MusicManager for better separation of concerns.
//

import AppKit
import Foundation

/// Service responsible for fetching and parsing lyrics for the currently playing track.
@MainActor
final class LyricsService: ObservableObject {
    static let shared = LyricsService()

    @Published var currentLyrics: String = ""
    @Published var isFetchingLyrics: Bool = false
    @Published var syncedLyrics: [(time: Double, text: String)] = [] {
        didSet { cachedTimeline = nil }
    }
    /// Times of the blank LRC lines, which mark instrumental breaks.
    @Published var breakTimes: [Double] = [] {
        didSet { cachedTimeline = nil }
    }
    /// Lines with word times, empty when LRCLIB has none for the song.
    @Published var timedLines: [Lyricsfile.Line] = [] {
        didSet { cachedTimeline = nil }
    }
    private var cachedTimeline: LyricsTimeline?

    /// Built once per set of lyrics, since views ask for it on every update.
    var timeline: LyricsTimeline {
        if let cachedTimeline { return cachedTimeline }
        let timeline = timedLines.isEmpty
            ? LyricsTimeline(lines: syncedLyrics, breakTimes: breakTimes)
            : LyricsTimeline(lines: timedLines)
        cachedTimeline = timeline
        return timeline
    }

    // Cache to avoid redundant fetches; NSCache evicts under memory pressure
    // instead of growing for the whole session.
    private final class LyricsEntry {
        let plain: String
        let synced: [(time: Double, text: String)]
        let breakTimes: [Double]
        let timedLines: [Lyricsfile.Line]
        init(
            plain: String,
            synced: [(time: Double, text: String)],
            breakTimes: [Double],
            timedLines: [Lyricsfile.Line]
        ) {
            self.timedLines = timedLines
            self.plain = plain
            self.synced = synced
            self.breakTimes = breakTimes
        }
    }
    private let lyricsCache = NSCache<NSString, LyricsEntry>()
    private var currentFetchTask: Task<Void, Never>?
    /// Track and duration of the last request, to spot a duration that arrives late.
    private var requested: (track: String, duration: Double)?
    /// LRCLIB lists several edits of a song; a duration this close marks the playing one.
    private nonisolated static let durationTolerance: Double = 3
    /// Spelling and blank lines alone make less difference than this.
    private nonisolated static let fullerLyricsRatio: Double = 1.05

    private init() {}

    // MARK: - Public API

    /// True when there are lyrics to show, or they are on the way.
    var hasContent: Bool {
        isFetchingLyrics
            || !syncedLyrics.isEmpty
            || !currentLyrics.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Fetches lyrics for the given track, preferring native Apple Music lyrics when available.
    func fetchLyrics(bundleIdentifier: String?, title: String, artist: String, duration: Double) async {
        // Cancel any pending fetch
        currentFetchTask?.cancel()

        guard !title.isEmpty else {
            clearLyrics()
            return
        }

        let track = trackKey(title: title, artist: artist)
        requested = (track, duration)

        // Check cache first. The duration is part of the key because it decides the edit.
        let cacheKey = "\(track)|\(Int(duration.rounded()))"
        if let cached = lyricsCache.object(forKey: cacheKey as NSString) {
            currentLyrics = cached.plain
            syncedLyrics = cached.synced
            breakTimes = cached.breakTimes
            timedLines = cached.timedLines
            isFetchingLyrics = false
            return
        }

        isFetchingLyrics = true
        currentLyrics = ""
        syncedLyrics = []
        breakTimes = []
        timedLines = []

        let task = Task { [weak self] in
            guard let self = self else { return }

            // Try Apple Music first if applicable
            if let bundleIdentifier = bundleIdentifier, bundleIdentifier.contains(MediaAppBundleID.appleMusic) {
                if let lyrics = await self.fetchAppleMusicLyrics() {
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        self.currentLyrics = lyrics
                        self.syncedLyrics = []
                        self.breakTimes = []
                        self.timedLines = []
                        self.isFetchingLyrics = false
                        let entry = LyricsEntry(plain: lyrics, synced: [], breakTimes: [], timedLines: [])
                        self.lyricsCache.setObject(entry, forKey: cacheKey as NSString)
                    }
                    return
                }
            }

            // Fallback to web
            guard !Task.isCancelled else { return }
            let webResult = await self.fetchLyricsFromWeb(title: title, artist: artist, duration: duration)

            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.currentLyrics = webResult.plain
                self.syncedLyrics = webResult.synced
                self.breakTimes = webResult.breakTimes
                self.timedLines = webResult.timedLines
                self.isFetchingLyrics = false
                if !webResult.plain.isEmpty {
                    let entry = LyricsEntry(
                        plain: webResult.plain,
                        synced: webResult.synced,
                        breakTimes: webResult.breakTimes,
                        timedLines: webResult.timedLines
                    )
                    self.lyricsCache.setObject(entry, forKey: cacheKey as NSString)
                }
            }
        }

        currentFetchTask = task
        await task.value
    }

    /// Clears all lyrics data.
    func clearLyrics() {
        currentFetchTask?.cancel()
        currentFetchTask = nil
        requested = nil
        currentLyrics = ""
        syncedLyrics = []
        breakTimes = []
        timedLines = []
        isFetchingLyrics = false
    }

    /// True when the track was last looked up without this duration.
    func needsRefetch(title: String, artist: String, duration: Double) -> Bool {
        guard let requested, requested.track == trackKey(title: title, artist: artist), duration > 0 else {
            return false
        }
        return requested.duration <= 0 || abs(requested.duration - duration) > Self.durationTolerance
    }

    /// Returns the lyric line at the given elapsed time for synced lyrics.
    func lyricLine(at elapsed: Double) -> String {
        lyricLineContext(at: elapsed).text
    }

    /// Returns the active synced lyric line and its timing window.
    func lyricLineContext(at elapsed: Double) -> (text: String, startTime: Double, endTime: Double?) {
        guard !syncedLyrics.isEmpty else { return (currentLyrics, 0, nil) }

        // Binary search for last line with time <= elapsed
        var low = 0
        var high = syncedLyrics.count - 1
        var idx = 0
        while low <= high {
            let mid = (low + high) / 2
            if syncedLyrics[mid].time <= elapsed {
                idx = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        let nextIndex = syncedLyrics.index(after: idx)
        let endTime = nextIndex < syncedLyrics.endIndex ? syncedLyrics[nextIndex].time : nil
        return (syncedLyrics[idx].text, syncedLyrics[idx].time, endTime)
    }

    // MARK: - Private Methods

    private func trackKey(title: String, artist: String) -> String {
        "\(normalizedQuery(title))|\(normalizedQuery(artist))"
    }

    private func fetchAppleMusicLyrics() async -> String? {
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: MediaAppBundleID.appleMusic)
        guard !runningApps.isEmpty else { return nil }

        let script = """
        tell application "Music"
            if it is running then
                if player state is playing or player state is paused then
                    try
                        set l to lyrics of current track
                        if l is missing value then
                            return ""
                        else
                            return l
                        end if
                    on error
                        return ""
                    end try
                else
                    return ""
                end if
            else
                return ""
            end if
        end tell
        """

        do {
            if let result = try await AppleScriptHelper.execute(script),
               let lyricsString = result.stringValue,
               !lyricsString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return lyricsString.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } catch {
            // Fall through to return nil
        }
        return nil
    }

    private func fetchLyricsFromWeb(title: String, artist: String, duration: Double) async -> (
        plain: String,
        synced: [(time: Double, text: String)],
        breakTimes: [Double],
        timedLines: [Lyricsfile.Line]
    ) {
        let cleanTitle = normalizedQuery(title)
        let cleanArtist = normalizedQuery(artist)

        guard let encodedTitle = cleanTitle.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return ("", [], [], [])
        }

        // Try with artist first, then without if no results
        let searchStrategies: [String] = {
            var strategies: [String] = []

            // Strategy 1: Search with artist (if provided)
            if !cleanArtist.isEmpty,
               let encodedArtist = cleanArtist.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                strategies.append("https://lrclib.net/api/search?track_name=\(encodedTitle)&artist_name=\(encodedArtist)")
            }

            // Strategy 2: Search with title only (always include as fallback)
            strategies.append("https://lrclib.net/api/search?track_name=\(encodedTitle)")

            return strategies
        }()

        for urlString in searchStrategies {
            guard let url = URL(string: urlString) else { continue }

            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 10

                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    continue
                }

                if let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                   let first = Self.findBestMatch(in: jsonArray, title: cleanTitle, artist: cleanArtist, duration: duration) {
                    let plain = (first["plainLyrics"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let synced = (first["syncedLyrics"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

                    if !plain.isEmpty || !synced.isEmpty {
                        let resolvedPlain = plain.isEmpty ? synced : plain
                        let parsed = Self.parseLRC(synced)
                        let timedLines = (first["lyricsfile"] as? String).flatMap(Lyricsfile.parse) ?? []
                        return (resolvedPlain, parsed.lines, parsed.breakTimes, timedLines)
                    }
                }
            } catch {
                continue
            }
        }

        return ("", [], [], [])
    }

    /// Find the best matching result from the search results based on title similarity
    nonisolated static func findBestMatch(
        in results: [[String: Any]],
        title: String,
        artist: String,
        duration: Double = 0
    ) -> [String: Any]? {
        guard !results.isEmpty else { return nil }

        // If only one result, use it
        if results.count == 1 { return results.first }

        let normalizedTitle = title.lowercased()
        let normalizedArtist = artist.lowercased()

        // Score each result and pick the best
        var bestResult: [String: Any]?
        var bestScore = 0

        func matchesDuration(_ result: [String: Any]) -> Bool {
            guard duration > 0, let resultDuration = result["duration"] as? Double else { return false }
            return abs(resultDuration - duration) <= durationTolerance
        }

        /// Distance in duration of a usable word-timed entry of the right length, else nil.
        func wordSyncDistance(of result: [String: Any]) -> Double? {
            guard result["hasWordSync"] as? Bool == true,
                  (result["lyricsfile"] as? String)?.isEmpty == false
            else {
                return nil
            }
            guard duration > 0 else { return 0 }
            guard matchesDuration(result), let resultDuration = result["duration"] as? Double else {
                return nil
            }
            return abs(resultDuration - duration)
        }

        /// Decides between entries that match the track equally well.
        func isBetter(_ result: [String: Any], than best: [String: Any]) -> Bool {
            // LRCLIB also holds truncated entries. Length decides only when it is clearly off,
            // since a plain "longest wins" could pick another edit with different timing.
            let length = lyricsLength(of: result)
            let bestLength = lyricsLength(of: best)
            if length > 2 * bestLength { return true }
            if bestLength > 2 * length { return false }

            let bestDistance = wordSyncDistance(of: best)
            if let distance = wordSyncDistance(of: result) {
                return bestDistance.map { distance < $0 } ?? true
            }
            // Some entries leave out repeated choruses, so of two that fit the track
            // the noticeably fuller one wins.
            return bestDistance == nil && matchesDuration(result) && matchesDuration(best)
                && Double(length) > Double(bestLength) * fullerLyricsRatio
        }

        for result in results {
            var score = 0

            // Check title match
            if let resultTitle = result["trackName"] as? String {
                if resultTitle.lowercased() == normalizedTitle {
                    score += 10
                } else if resultTitle.lowercased().contains(normalizedTitle) || normalizedTitle.contains(resultTitle.lowercased()) {
                    score += 5
                }
            }

            // Check artist match (bonus if provided and matches)
            if !normalizedArtist.isEmpty, let resultArtist = result["artistName"] as? String {
                if resultArtist.lowercased() == normalizedArtist {
                    score += 8
                } else if resultArtist.lowercased().contains(normalizedArtist) || normalizedArtist.contains(resultArtist.lowercased()) {
                    score += 4
                }
            }

            if matchesDuration(result) {
                score += 4
            }

            // Prefer results with lyrics
            if let plain = result["plainLyrics"] as? String, !plain.isEmpty {
                score += 2
            }
            if let synced = result["syncedLyrics"] as? String, !synced.isEmpty {
                // Enough to beat an untimed entry whose artist is spelled exactly like the
                // player's, unless the times belong to another edit.
                score += duration > 0 && !matchesDuration(result) ? 3 : 5
            }

            let winsTie = score == bestScore && bestResult.map { isBetter(result, than: $0) } == true

            if score > bestScore || winsTie {
                bestScore = score
                bestResult = result
            }
        }

        return bestResult ?? results.first
    }

    private nonisolated static func lyricsLength(of result: [String: Any]) -> Int {
        let synced = result["syncedLyrics"] as? String ?? ""
        return synced.isEmpty ? (result["plainLyrics"] as? String ?? "").count : synced.count
    }

    // MARK: - Synced lyrics helpers

    nonisolated static func parseLRC(_ lrc: String) -> (lines: [(time: Double, text: String)], breakTimes: [Double]) {
        var result: [(Double, String)] = []
        var breakTimes: [Double] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return ([], []) }

        for lineSub in lrc.split(separator: "\n") {
            let line = String(lineSub)
            let nsLine = line as NSString

            guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)) else {
                continue
            }

            let minStr = nsLine.substring(with: match.range(at: 1))
            let secStr = nsLine.substring(with: match.range(at: 2))
            let msRange = match.range(at: 3)
            let msStr = msRange.location != NSNotFound ? nsLine.substring(with: msRange) : "0"

            let minutes = Double(minStr) ?? 0
            let seconds = Double(secStr) ?? 0
            // Handle both centiseconds (2 digits) and milliseconds (3 digits)
            let msValue = Double(msStr) ?? 0
            let msDivisor = msStr.count == 3 ? 1000.0 : 100.0
            let time = minutes * 60 + seconds + msValue / msDivisor

            let textStart = match.range.location + match.range.length
            let text = nsLine.substring(from: textStart).trimmingCharacters(in: .whitespaces)
            if text.isEmpty {
                breakTimes.append(time)
            } else {
                result.append((time, text))
            }
        }

        return (result.sorted { $0.0 < $1.0 }, breakTimes.sorted())
    }

    private func normalizedQuery(_ string: String) -> String {
        string
            .folding(options: .diacriticInsensitive, locale: .current)
            .replacingOccurrences(of: "\u{FFFD}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
