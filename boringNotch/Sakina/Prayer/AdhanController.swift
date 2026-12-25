import AppKit
import AVFoundation
import Combine
import Defaults
import Observation
import SakinaKit

@MainActor
@Observable
final class AdhanController: NSObject, AVAudioPlayerDelegate {
    static let shared = AdhanController()
    static let noticeDuration: Duration = .seconds(PrayerAlertQueue.noticeDuration)

    private var queue = PrayerAlertQueue()
    private var session = AdhanSoundSession()
    private var testedRecording: AdhanRecording?

    @ObservationIgnored private(set) var currentAlert: PrayerAlert?
    @ObservationIgnored private var planner: PrayerAlertPlanner?
    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var silentAdhanTask: Task<Void, Never>?
    @ObservationIgnored private var pausedPlayer: NSRunningApplication?
    @ObservationIgnored private var quranPlayer: QuranPlayer?
    @ObservationIgnored private var playbackObserver: AnyCancellable?
    @ObservationIgnored private var settingsTask: Task<Void, Never>?
    @ObservationIgnored private var volumeTask: Task<Void, Never>?

    private static let retryInterval: TimeInterval = 6 * 60 * 60

    #if DEBUG
    private let isMuted = ProcessInfo.processInfo.arguments.contains("--mute-adhan")
    #else
    private let isMuted = false
    #endif

    override private init() {
        super.init()
        observe(NSWorkspace.willSleepNotification, in: NSWorkspace.shared.notificationCenter) { $0.willSleep() }
        volumeTask = Task { [weak self] in
            for await _ in Defaults.updates(.adhanVolume, initial: false) {
                self?.applyVolume()
            }
        }
    }

    var isTestingSound: Bool {
        session.sound == .test
    }

    var isAdhanSounding: Bool {
        session.sound == .adhan
    }

    var isAudible: Bool {
        session.sound != nil && !isMuted
    }

    func isTesting(_ recording: AdhanRecording) -> Bool {
        isTestingSound && testedRecording == recording
    }

    func start() {
        guard planner == nil else { return }
        planner = PrayerAlertPlanner(scheduler: PrayerConfiguration.current?.scheduler, now: .now)
        observeSystem()
        observeLocation()
        settingsTask = Task { [weak self] in
            for await _ in Defaults.updates(.prayerPreferences, initial: false) {
                self?.reschedule()
            }
        }
        arm()

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--test-adhan") {
            testAdhan(after: .seconds(10))
        } else if ProcessInfo.processInfo.arguments.contains("--test-fajr-adhan") {
            testAdhan(.fajr, after: .seconds(10))
        }
        #endif
    }

    func playNow(_ prayer: SakinaPrayer) {
        present([.adhan(PrayerEvent(prayer: prayer, time: .now))])
    }

    func dismiss(_ alert: PrayerAlert) {
        switch alert {
        case .adhan:
            guard alert == queue.current else { return }
            endAdhan(resumesPlayback: true)
        case .silent, .lateNotice:
            queue.dismiss(alert)
            updateNotch()
        }
    }

    func alertShown() {
        guard let currentAlert, !currentAlert.isAdhan else { return }
        queue.show(currentAlert, at: .now)
        updateNotch()
    }

    func alertExpired() {
        guard let currentAlert, !currentAlert.isAdhan else { return }
        dismiss(currentAlert)
    }

    func startSoundTest(_ recording: AdhanRecording) {
        guard session.sound == nil else { return }
        testedRecording = recording
        startSound(.test, recording: recording)
        NSLog("Adhan test started, muted: \(isMuted), file: \(player?.url?.lastPathComponent ?? "none")")
        if player == nil {
            stopSoundTest()
        }
    }

    func stoppedByUser() {
        session.stoppedByUser()
    }

    func startAfterwards(_ player: QuranPlayer) {
        session.startAfterwards()
        quranPlayer = player
    }

    func stopSoundTest() {
        endSoundTest(resumesPlayback: true)
    }

    func meterLevel() -> Double {
        guard let player, player.isPlaying else { return 0 }
        player.updateMeters()
        let decibels = Double(player.averagePower(forChannel: 0))
        return min(max((decibels + 45) / 45, 0), 1)
    }

    #if DEBUG
    func testAdhan(_ prayer: SakinaPrayer? = nil, after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            playNow(prayer ?? PrayerConfiguration.current?.scheduler.current(at: .now)?.prayer ?? .dhuhr)
        }
    }
    #endif

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.didWakeNotification, in: workspace) { $0.didWake() }
        observe(.NSSystemClockDidChange, in: .default) { $0.handle { $0.clockChanged(at: $1) } }
    }

    private func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        perform action: @escaping @Sendable @MainActor (AdhanController) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
    }

    private func observeLocation() {
        withObservationTracking {
            _ = PrayerLocationProvider.shared.revision
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.observeLocation()
                self?.reschedule()
            }
        }
    }

    private func reschedule() {
        let scheduler = PrayerConfiguration.current?.scheduler
        handle { $0.reschedule(scheduler, at: $1) }
    }

    private func willSleep() {
        planner?.sleep()
        arm()
        endSoundTest(resumesPlayback: false)
        if case .adhan = queue.current {
            endAdhan(resumesPlayback: false)
        }
    }

    private func didWake() {
        queue.expireSilentAlerts(at: .now)
        handle { $0.wake(at: $1) }
    }

    private func handle(_ trigger: (inout PrayerAlertPlanner, Date) -> [PrayerAlert]) {
        guard var planner else { return }
        let alerts = planner.alerts(mode: { Defaults[.prayerAlertMode(for: $0)] }, after: { trigger(&$0, .now) })
        self.planner = planner
        present(alerts)
        arm()
    }

    private func arm() {
        timer?.cancel()
        timer = nil
        guard let planner else { return }
        let now = Date.now
        let delay = planner.nextFireDate(after: now)?.timeIntervalSince(now) ?? Self.retryInterval
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        timer.schedule(wallDeadline: .now() + delay, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.handle { $0.timerFired(at: $1) }
            }
        }
        timer.resume()
        self.timer = timer
    }

    private func present(_ alerts: [PrayerAlert]) {
        for alert in alerts {
            queue.add(alert)
            switch alert {
            case .adhan(let event):
                beginAdhan(event)
            case .silent(let event):
                NSLog("Silent alert queued: \(event.prayer.rawValue)")
            case .lateNotice(let event):
                NSLog("Late notice queued: \(event.prayer.rawValue)")
            }
        }
        updateNotch()
    }

    private func updateNotch() {
        guard queue.current != currentAlert else { return }
        currentAlert = queue.current
        if let currentAlert {
            NotchSlotController.shared.post(.prayerAlert(isAdhan: currentAlert.isAdhan))
        } else {
            NotchSlotController.shared.withdraw(.adhan)
        }
    }

    private func beginAdhan(_ event: PrayerEvent) {
        startSound(.adhan, recording: AdhanRecording(voice: Defaults[.adhanVoice], prayer: event.prayer))
        NSLog("Adhan started: \(event.prayer.rawValue), muted: \(isMuted), file: \(player?.url?.lastPathComponent ?? "none")")
        if player == nil {
            silentAdhanTask = Task { [weak self] in
                try? await Task.sleep(for: Self.noticeDuration)
                guard !Task.isCancelled else { return }
                self?.endAdhan(resumesPlayback: true)
            }
        }
    }

    private func startSound(_ sound: AdhanSoundSession.Sound, recording: AdhanRecording) {
        pausePlayback(for: sound)
        silentAdhanTask?.cancel()
        player?.stop()
        player = makePlayer(recording: recording)
    }

    private func makePlayer(recording: AdhanRecording) -> AVAudioPlayer? {
        let systemSound = URL(fileURLWithPath: "/System/Library/Sounds/Glass.aiff")
        let bundled = Bundle.main.url(forResource: recording.fileName, withExtension: "mp3")
        for url in [bundled, systemSound].compactMap({ $0 }) {
            guard let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.delegate = self
            player.isMeteringEnabled = true
            player.volume = volume
            player.numberOfLoops = url == systemSound ? 4 : 0
            if player.play() { return player }
        }
        return nil
    }

    private var volume: Float {
        isMuted ? 0 : Float(min(max(Defaults[.adhanVolume], 0), 1))
    }

    private func applyVolume() {
        player?.volume = volume
    }

    private func pausePlayback(for sound: AdhanSoundSession.Sound) {
        let music = MusicManager.shared
        let musicIsPlaying = music.isPlaying || music.isConnecting
        let shouldPause = session.start(sound, musicIsPlaying: musicIsPlaying && !isMuted, at: .now)
        if playbackObserver == nil {
            playbackObserver = music.$isPlaying.dropFirst().sink { [weak self] isPlaying in
                MainActor.assumeIsolated {
                    guard MusicManager.shared.quranPlayer == nil else { return }
                    self?.session.playbackChanged(isPlaying: isPlaying)
                }
            }
        }
        if let player = music.quranPlayer {
            guard !isMuted else { return }
            quranPlayer = player
            pausedPlayer = nil
            player.adhanBegan()
        } else if shouldPause {
            pausedPlayer = music.bundleIdentifier.flatMap {
                NSRunningApplication.runningApplications(withBundleIdentifier: $0).first
            }
            music.pause()
        }
    }

    private func endSound(resumesPlayback: Bool) {
        silentAdhanTask?.cancel()
        player?.stop()
        player = nil
        playbackObserver = nil
        let playerHasQuit = pausedPlayer?.isTerminated == true
        let resumes = session.end(resumesPlayback: resumesPlayback, playerHasQuit: playerHasQuit, at: .now)
        let sakinaHasSlot = MusicManager.shared.quranPlayer != nil
        quranPlayer?.adhanEnded(resume: resumes && sakinaHasSlot)
        if resumes, !sakinaHasSlot {
            MusicManager.shared.play()
        }
        quranPlayer = nil
        pausedPlayer = nil
    }

    private func endAdhan(resumesPlayback: Bool) {
        guard let alert = queue.current, case .adhan = alert else { return }
        endSound(resumesPlayback: resumesPlayback)
        queue.dismiss(alert)
        updateNotch()
        NSLog("Adhan ended")
    }

    private func endSoundTest(resumesPlayback: Bool) {
        guard isTestingSound else { return }
        endSound(resumesPlayback: resumesPlayback)
        NSLog("Adhan test ended")
    }

    private func playerDidStop(_ id: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == id else { return }
        if isTestingSound {
            stopSoundTest()
        } else {
            endAdhan(resumesPlayback: true)
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in
            self.playerDidStop(id)
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let id = ObjectIdentifier(player)
        Task { @MainActor in
            self.playerDidStop(id)
        }
    }
}

private extension PrayerAlert {
    var isAdhan: Bool {
        if case .adhan = self { true } else { false }
    }
}
