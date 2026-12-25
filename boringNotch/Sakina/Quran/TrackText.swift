import AppKit
import Defaults
import Observation
import SakinaKit

@MainActor
@Observable
final class TrackText {
    enum Content: Equatable {
        case none, loading, verses(VerseTimeline, surah: Int), lyrics(TrackLyrics)
    }

    private struct Playing: Equatable {
        let track: TrackInfo
        let bundleID: String?

        var isOwn: Bool { bundleID == bundleIdentifier }

        func isSame(as other: Playing) -> Bool {
            bundleID == other.bundleID && track.title == other.track.title && track.artist == other.track.artist
                && track.album == other.track.album && abs(track.length - other.track.length) < 0.5
        }
    }

    private struct TooEarly: Error {}

    private enum Step: Equatable {
        case waiting(until: Date), settling, reading, done
    }

    private enum Readers {
        static let matcher = RecitationMatcher(reciters: Recitations.reciters)
        static let quranGuard = QuranTextGuard(text: .bundled)
    }

    static let shared = TrackText(fetch: TrackText.fetch, appleMusicLyrics: TrackText.lyricsInMusic)

    private static let settling: Duration = .seconds(1)
    private static let waitAfterFailure: TimeInterval = 60
    private static let longestExtraWait: TimeInterval = 5
    private static let mostAnswers = 100

    private var found = Content.none
    private var playing: Playing?
    private var showsVerses = Defaults[.showsVerses]

    @ObservationIgnored private let fetch: (URLRequest) async throws -> (Data, HTTPURLResponse)
    @ObservationIgnored private let appleMusicLyrics: () async -> String?
    @ObservationIgnored private var showsLyrics = Defaults[.enableLyrics]
    @ObservationIgnored private var step = Step.waiting(until: .distantPast)
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var settings: Task<Void, Never>?
    @ObservationIgnored private var isPlaying = false
    @ObservationIgnored private var hasFailed = false
    @ObservationIgnored private var pausedUntil = Date.distantPast
    @ObservationIgnored private var answers: [TrackInfo: LRCLIB.Answer] = [:]
    @ObservationIgnored private var answered: [TrackInfo] = []

    init(
        fetch: @escaping (URLRequest) async throws -> (Data, HTTPURLResponse),
        appleMusicLyrics: @escaping () async -> String?
    ) {
        self.fetch = fetch
        self.appleMusicLyrics = appleMusicLyrics
        settings = Task { [weak self] in
            for await _ in Defaults.updates([.showsVerses, .enableLyrics], initial: false) {
                self?.settingsChanged()
            }
        }
    }

    deinit {
        settings?.cancel()
        task?.cancel()
    }

    var content: Content {
        guard playing?.isOwn == true else { return found }
        guard showsVerses, let player = MusicManager.shared.quranPlayer, case .surah(_, let surah) = player.item,
              let timeline = player.timeline
        else { return .none }
        return .verses(timeline, surah: surah)
    }

    func trackChanged(_ track: TrackInfo, bundleID: String?, isPlaying: Bool = true) {
        let new = Playing(track: track, bundleID: bundleID)
        if playing?.isSame(as: new) != true {
            forget()
            playing = new
        }
        self.isPlaying = isPlaying
        startIfDue(settles: true)
    }

    func notchOpened() {
        startIfDue(settles: false)
    }

    private func startIfDue(settles: Bool) {
        guard isPlaying, case .waiting(let date) = step, date <= .now else { return }
        start(settles: settles)
    }

    private func settingsChanged() {
        showsVerses = Defaults[.showsVerses]
        showsLyrics = Defaults[.enableLyrics]
        switch found {
        case .verses where !showsVerses, .loading where !showsLyrics, .lyrics where !showsLyrics: forget()
        case .none: break
        default: return
        }
        if step != .settling || !showsVerses && !showsLyrics { start(settles: false) }
    }

    private func forget() {
        task?.cancel()
        step = .waiting(until: .distantPast)
        hasFailed = false
        if found != .none { found = .none }
    }

    private func start(settles: Bool) {
        task?.cancel()
        guard showsVerses || showsLyrics, let playing, !playing.isOwn else {
            step = .waiting(until: .distantPast)
            return
        }
        step = settles ? .settling : .reading
        task = Task { [weak self] in
            if settles { try? await Task.sleep(for: Self.settling) }
            guard !Task.isCancelled else { return }
            await self?.read(playing)
        }
    }

    private func read(_ playing: Playing) async {
        step = .reading
        let track = playing.track
        let kind = await Task.detached(priority: .userInitiated) { Readers.matcher.kind(of: track) }.value
        guard !Task.isCancelled else { return }
        switch kind {
        case .recitation(let reciter, let surah):
            if showsVerses { await readVerses(reciter: reciter, surah: surah, length: track.length) }
        case .song:
            if showsLyrics { await readLyrics(of: playing) }
        case .unknownRecitation:
            break
        }
        if !Task.isCancelled, step == .reading { step = .done }
    }

    private func readVerses(reciter: Reciter.ID, surah: Int, length: TimeInterval) async {
        let timeline = await Task.detached(priority: .userInitiated) {
            _ = QuranText.bundled
            return VerseTimeline(reciter: reciter, surah: surah, audioLength: length)
        }.value
        guard !Task.isCancelled, let timeline else { return }
        found = .verses(timeline, surah: surah)
    }

    private func readLyrics(of playing: Playing) async {
        guard LRCLIB.canAsk(for: playing.track) else { return }
        do {
            let answer = try await answer(for: playing.track)
            guard !Task.isCancelled else { return }
            switch answer {
            case .lyrics(let lyrics): found = .lyrics(lyrics)
            case .quran: found = .none
            case .nothing:
                let text = await ownLyrics(of: playing)
                guard !Task.isCancelled else { return }
                found = text.map { .lyrics(.plain($0)) } ?? .none
            }
        } catch {
            guard !Task.isCancelled else { return }
            found = .none
            if !(error is TooEarly) {
                guard !hasFailed else { return }
                hasFailed = true
            }
            step = .waiting(until: pausedUntil > .now ? pausedUntil : .now + Self.waitAfterFailure)
        }
    }

    private func answer(for track: TrackInfo) async throws -> LRCLIB.Answer {
        if let known = answers[track] { return known }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard pausedUntil <= .now else { throw TooEarly() }
        found = .loading
        let answer: LRCLIB.Answer
        if let data = try await data(for: LRCLIB.getRequest(for: track, version: version)) {
            answer = await Self.read { LRCLIB.answer(fromGet: data, track: track, quranGuard: $0) }
        } else if let data = try await data(for: LRCLIB.searchRequest(for: track, version: version)) {
            answer = await Self.read { LRCLIB.answer(fromSearch: data, track: track, quranGuard: $0) }
        } else {
            answer = .nothing
        }
        keep(answer, for: track)
        return answer
    }

    private func data(for request: URLRequest) async throws -> Data? {
        try Task.checkCancellation()
        let (data, response) = try await fetch(request)
        if let date = LRCLIB.retryDate(
            status: response.statusCode, retryAfter: response.value(forHTTPHeaderField: "Retry-After"), now: .now
        ) {
            pausedUntil = max(pausedUntil, date + .random(in: 0...Self.longestExtraWait))
        }
        try Task.checkCancellation()
        switch response.statusCode {
        case 200: return data
        case 404: return nil
        default: throw URLError(.badServerResponse)
        }
    }

    private func keep(_ answer: LRCLIB.Answer, for track: TrackInfo) {
        if answers.updateValue(answer, forKey: track) == nil { answered.append(track) }
        if answered.count > Self.mostAnswers { answers[answered.removeFirst()] = nil }
    }

    private func ownLyrics(of playing: Playing) async -> String? {
        guard playing.bundleID?.contains("com.apple.Music") == true, let text = await appleMusicLyrics() else {
            return nil
        }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty, await !Self.read({ $0.containsQuran(lines) }) else { return nil }
        return lines.joined(separator: "\n")
    }

    private static func read<Answer: Sendable>(
        _ body: @escaping @Sendable (QuranTextGuard) -> Answer
    ) async -> Answer {
        await Task.detached(priority: .userInitiated) { body(Readers.quranGuard) }.value
    }

    private static let session = URLSession(configuration: .ephemeral)

    private static func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, response)
    }

    private static func lyricsInMusic() async -> String? {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty else {
            return nil
        }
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
        return try? await AppleScriptHelper.execute(script)?.stringValue
    }
}
