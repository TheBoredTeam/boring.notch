import AppKit
import Combine
import Observation
import SakinaKit

@MainActor
@Observable
final class QuranPlayer: MediaControllerProtocol {
    static let shared = QuranPlayer(engine: AVPlayerEngine())

    private static let longestPause: Duration = .seconds(1)
    private static let settling: Duration = .seconds(1)
    private static let endMargin: TimeInterval = 5

    private(set) var timeline: VerseTimeline?
    private(set) var lacksVerses = false
    private var isStalled = false
    private var hasStarted = false
    private var session = QuranSession()

    @ObservationIgnored private let engine: any QuranAudioEngine
    @ObservationIgnored private let mediaKeys: any MediaKeys
    @ObservationIgnored nonisolated(unsafe) private let states = PassthroughSubject<PlaybackState, Never>()
    @ObservationIgnored private var handover = PlaybackHandover(ownBundleID: bundleIdentifier)
    @ObservationIgnored private var volume = 1.0
    @ObservationIgnored private var place: TimeInterval = 0
    @ObservationIgnored private var startPlace: TimeInterval = 0
    @ObservationIgnored private var isOpen = false
    @ObservationIgnored private var isPausingSource = false
    @ObservationIgnored private var isSettling = false
    @ObservationIgnored private var slotTurn = 0
    @ObservationIgnored private var heldStart: (() -> Void)?
    @ObservationIgnored private var slotTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?

    init(engine: any QuranAudioEngine, mediaKeys: (any MediaKeys)? = nil) {
        self.engine = engine
        self.mediaKeys = mediaKeys ?? SystemMediaKeys()
        self.mediaKeys.onCommand = { [weak self] in self?.obey($0) }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
            }
        }
    }

    var item: QuranItem? { session.item }
    var phase: QuranSession.Phase { session.phase }
    var isAdvancing: Bool { phase == .playing && !isStalled }

    var canSeek: Bool { hasStarted && item?.isLive == false }
    var canGoBack: Bool { item?.isLive == true || canSeek && timeline != nil }
    var canGoForward: Bool { item?.isLive == true || canSeek && timeline?.startOfNextVerse(at: playedPlace) != nil }

    func choose(_ item: QuranItem) {
        guard Self.address(of: item) != nil else { return }
        begin { $0.choose(item, adhanSounds: $1) }
    }

    func adhanBegan() {
        let place = playedPlace
        change { $0.adhanBegan(at: place) }
    }

    func adhanEnded(resume: Bool) {
        change { $0.adhanEnded(resume: resume) }
    }

    func sourceReported(_ state: PlaybackState) {
        if handover.awaitsFirstReport, !state.isPlaying, state.lastUpdated == .distantPast { return }
        if isSettling {
            guard !state.isPlaying, state.bundleIdentifier != bundleIdentifier else { return }
            settle()
        }
        guard handover.sourceReported(bundleID: state.bundleIdentifier, isPlaying: state.isPlaying) else { return }
        let place = playedPlace
        change { $0.otherMusicStarted(at: place) }
    }

    func sourceChanged(isRunning: Bool) {
        handover.sourceChanged(isRunning: isRunning)
    }

    func quit() {
        retryTask?.cancel()
        leaveSlot()
        engine.close()
    }

    nonisolated var playbackStatePublisher: AnyPublisher<PlaybackState, Never> { states.eraseToAnyPublisher() }
    nonisolated var supportsVolumeControl: Bool { true }
    nonisolated var supportsFavorite: Bool { false }
    nonisolated func isActive() -> Bool { true }

    func play() async { start() }
    func pause() async { stop() }
    func togglePlay() async { toggle() }
    func nextTrack() async { next() }
    func previousTrack() async { previous() }
    func seek(to time: Double) async { move(to: time) }
    func updatePlaybackInfo() async { publish() }
    func setFavorite(_ favorite: Bool) async {}
    func toggleShuffle() async {}
    func toggleRepeat() async {}

    func setVolume(_ level: Double) async {
        volume = min(max(level, 0), 1)
        engine.setVolume(Float(volume))
        publish()
    }

    private func start() {
        begin { $0.play(adhanSounds: $1) }
    }

    private func stop() {
        let place = playedPlace
        change { $0.stop(at: place) }
    }

    private func toggle() {
        session.isActive ? stop() : start()
    }

    private func next() {
        switch item {
        case .station(let id): chooseStation(1, from: id)
        case .surah: timeline?.startOfNextVerse(at: playedPlace).map(move)
        case nil: break
        }
    }

    private func previous() {
        switch item {
        case .station(let id): chooseStation(-1, from: id)
        case .surah: move(to: timeline?.startOfPreviousVerse(at: playedPlace) ?? 0)
        case nil: break
        }
    }

    private func chooseStation(_ step: Int, from id: QuranStation.ID) {
        let stations = QuranStations.all.map { QuranItem.station($0.id) }.filter { Self.address(of: $0) != nil }
        guard let index = stations.firstIndex(of: .station(id)) else { return }
        choose(stations[(index + step + stations.count) % stations.count])
    }

    private func move(to newPlace: TimeInterval) {
        guard hasStarted, item?.isLive == false, newPlace.isFinite else { return }
        let target = min(max(newPlace, 0), length)
        session.seeked(from: playedPlace, to: target)
        engine.seek(to: target)
        publish()
        MusicManager.shared.positionJumped()
    }

    private func obey(_ command: MediaCommand) {
        switch command {
        case .play: start()
        case .pause: stop()
        case .toggle: toggle()
        case .next: next()
        case .previous: previous()
        case .seek(let place): move(to: place)
        }
    }

    private func begin(_ step: (inout QuranSession, Bool) -> [QuranSession.Effect]) {
        let adhan = AdhanController.shared
        let adhanSounds = adhan.isAudible
        change { step(&$0, adhanSounds) }
        if adhanSounds, session.isActive { adhan.startAfterwards(self) }
    }

    private func change(_ step: (inout QuranSession) -> [QuranSession.Effect]) {
        let before = session
        let effects = step(&session)
        guard session != before || !effects.isEmpty else { return }
        retryTask?.cancel()
        if item != before.item {
            timeline = nil
            lacksVerses = false
            place = 0
        } else if item?.isLive == false {
            place = playedPlace
        }
        effects.forEach(perform)
        if before.isActive, !session.isActive { AdhanController.shared.stoppedByUser() }
        publish()
    }

    private func perform(_ effect: QuranSession.Effect) {
        switch effect {
        case .open(let item, let place, let attempt):
            self.place = place
            afterPause { $0.open(item, at: place, attempt: attempt) }
        case .resume:
            afterPause { $0.engine.resume() }
        case .pause:
            heldStart = nil
            engine.pause()
        case .closeStream:
            heldStart = nil
            isOpen = false
            hasStarted = false
            isStalled = false
            engine.close()
        case .retry(let delay, let attempt):
            retryTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.change { $0.retryDue(attempt: attempt) }
            }
        case .takeSlot:
            takeSlot()
        case .releaseSlot:
            leaveSlot()
            MusicManager.shared.hideQuranPlayer()
        }
    }

    private func open(_ item: QuranItem, at place: TimeInterval, attempt: Int) {
        guard let address = Self.address(of: item) else { return }
        engine.onStarted = { [weak self] in self?.started(attempt) }
        engine.onStalled = { [weak self] in self?.stalled(attempt) }
        engine.onPaused = { [weak self] in self?.paused(attempt) }
        engine.onEnded = { [weak self] in self?.ended(attempt) }
        engine.onFailed = { [weak self] in self?.failed(attempt) }
        engine.setVolume(Float(volume))
        isOpen = true
        engine.open(address, at: place)
    }

    private func takeSlot() {
        let music = MusicManager.shared
        let sourceIsPlaying = music.sourceIsPlaying
        handover.tookSlot(sourceIsPlaying: sourceIsPlaying)
        music.showQuranPlayer(self)
        guard sourceIsPlaying else { return }
        isPausingSource = true
        isSettling = true
        let turn = slotTurn
        Task { [weak self] in
            await music.pauseSource()
            guard let self, self.slotTurn == turn else { return }
            self.sourceWasAsked()
        }
        slotTask = Task { [weak self] in
            try? await Task.sleep(for: Self.longestPause)
            guard !Task.isCancelled else { return }
            self?.sourceWasAsked()
            try? await Task.sleep(for: Self.settling)
            guard !Task.isCancelled else { return }
            self?.settle()
        }
    }

    private func leaveSlot() {
        slotTurn += 1
        slotTask?.cancel()
        heldStart = nil
        isPausingSource = false
        isSettling = false
        mediaKeys.clear()
    }

    private func sourceWasAsked() {
        guard isPausingSource else { return }
        isPausingSource = false
        heldStart?()
        heldStart = nil
    }

    private func settle() {
        slotTask?.cancel()
        sourceWasAsked()
        isSettling = false
        publish()
    }

    private func afterPause(_ start: @escaping (QuranPlayer) -> Void) {
        guard isPausingSource else { return start(self) }
        heldStart = { [weak self] in
            if let self { start(self) }
        }
    }

    private func started(_ attempt: Int) {
        guard isCurrent(attempt) else { return }
        if !hasStarted {
            hasStarted = true
            startPlace = engine.place
        }
        isStalled = false
        session.engineStarted(attempt: attempt)
        readTimeline()
        publish()
    }

    private func stalled(_ attempt: Int) {
        guard isCurrent(attempt), hasStarted else { return }
        isStalled = true
        publish()
    }

    private func paused(_ attempt: Int) {
        guard isCurrent(attempt) else { return }
        stop()
    }

    private func ended(_ attempt: Int) {
        guard isCurrent(attempt) else { return }
        if item?.isLive == false, playedPlace >= min(length, recordedLength) - Self.endMargin {
            change { $0.reachedEnd(attempt: attempt) }
        } else {
            failed(attempt)
        }
    }

    private func failed(_ attempt: Int) {
        guard isCurrent(attempt) else { return }
        let place = playedPlace
        change { $0.engineFailed(attempt: attempt, at: place) }
    }

    private func isCurrent(_ attempt: Int) -> Bool {
        isOpen && attempt == session.attempt
    }

    private func readTimeline() {
        guard timeline == nil, let item, case .surah(let reciter, let number) = item, let length = engine.length else {
            return
        }
        Task { [weak self] in
            let timeline = await Task.detached(priority: .userInitiated) {
                _ = QuranText.bundled
                return VerseTimeline(reciter: reciter, surah: number, audioLength: length)
            }.value
            guard let self, self.item == item else { return }
            self.timeline = timeline
            self.lacksVerses = timeline == nil
        }
    }

    var playedPlace: TimeInterval {
        guard hasStarted else { return place }
        let now = engine.place
        guard now.isFinite else { return place }
        return item?.isLive == true ? now - startPlace : now
    }

    var length: TimeInterval {
        item?.isLive == false ? engine.length ?? recordedLength : 0
    }

    private var recordedLength: TimeInterval {
        guard case .surah(let reciter, let number) = item else { return 0 }
        return Self.reciter(reciter)?.length(ofSurah: number) ?? 0
    }

    private func publish() {
        guard MusicManager.shared.quranPlayer === self, let state else { return }
        states.send(state)
        if !isSettling { mediaKeys.show(state) }
    }

    private var state: PlaybackState? {
        guard let item else { return nil }
        let names = Self.names(of: item)
        return PlaybackState(
            bundleIdentifier: bundleIdentifier,
            isPlaying: phase == .playing,
            title: names.title,
            artist: names.artist,
            album: "",
            currentTime: item.isLive ? 0 : playedPlace,
            duration: length,
            playbackRate: isStalled ? 0 : 1,
            lastUpdated: .now,
            artwork: QuranArtwork.data(for: item),
            volume: volume,
            isLive: item.isLive,
            isConnecting: phase == .connecting
        )
    }

    private static func names(of item: QuranItem) -> (title: String, artist: String) {
        let language = CityCatalog.language
        switch item {
        case .station(let id):
            let station = QuranStations.all.first { $0.id == id }
            return (station?.detail.text(in: language) ?? "", station?.name.text(in: language) ?? "")
        case .surah(let id, let number):
            return (
                QuranPages.surahNames[number - 1].text(in: language), reciter(id)?.name.text(in: language) ?? ""
            )
        }
    }

    private static func address(of item: QuranItem) -> URL? {
        switch item {
        case .station(let id):
            guard case .stream(let url) = QuranStations.all.first(where: { $0.id == id })?.source else { return nil }
            return url
        case .surah(let id, let number):
            guard QuranPages.surahNames.indices.contains(number - 1) else { return nil }
            return reciter(id)?.audioURL(surah: number)
        }
    }

    private static func reciter(_ id: Reciter.ID) -> Reciter? {
        Recitations.reciters.first { $0.id == id }
    }
}
