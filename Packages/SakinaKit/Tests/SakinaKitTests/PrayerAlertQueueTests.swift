import Foundation
import SakinaKit
import Testing

struct PrayerAlertQueueTests {
    private let fajr = PrayerEvent(prayer: .fajr, time: Date(timeIntervalSince1970: 0))
    private let dhuhr = PrayerEvent(prayer: .dhuhr, time: Date(timeIntervalSince1970: 25_000))
    private let asr = PrayerEvent(prayer: .asr, time: Date(timeIntervalSince1970: 35_000))

    private func queue(_ alerts: PrayerAlert...) -> PrayerAlertQueue {
        var queue = PrayerAlertQueue()
        alerts.forEach { queue.add($0) }
        return queue
    }

    @Test func showsNoticesOneAfterAnother() {
        var queue = queue(.lateNotice(fajr), .lateNotice(dhuhr))
        #expect(queue.current == .lateNotice(fajr))
        queue.dismiss(.lateNotice(fajr))
        #expect(queue.current == .lateNotice(dhuhr))
        queue.dismiss(.lateNotice(dhuhr))
        #expect(queue.current == nil)
        queue.dismiss(.lateNotice(dhuhr))
        #expect(queue.current == nil)
    }

    @Test func showsTheAdhanThenTheSilentAlertThenNotices() {
        var queue = queue(.lateNotice(fajr), .silent(dhuhr), .adhan(asr))
        #expect(queue.current == .adhan(asr))
        queue.dismiss(.adhan(asr))
        #expect(queue.current == .silent(dhuhr))
        queue.dismiss(.silent(dhuhr))
        #expect(queue.current == .lateNotice(fajr))
        queue.dismiss(.lateNotice(fajr))
        #expect(queue.current == nil)
    }

    @Test func showsSilentAlertsOneAfterAnother() {
        var queue = queue(.silent(dhuhr), .silent(asr))
        #expect(queue.current == .silent(dhuhr))
        queue.dismiss(.silent(dhuhr))
        #expect(queue.current == .silent(asr))
    }

    @Test func dismissesTheGivenAlertBehindAnAdhan() {
        var queue = queue(.lateNotice(fajr), .silent(dhuhr), .adhan(asr))
        queue.dismiss(.silent(dhuhr))
        #expect(queue.current == .adhan(asr))
        queue.dismiss(.adhan(asr))
        #expect(queue.current == .lateNotice(fajr))
    }

    @Test func ignoresAnAlertThatIsNoLongerQueued() {
        var queue = queue(.lateNotice(fajr), .silent(dhuhr))
        queue.dismiss(.adhan(dhuhr))
        queue.dismiss(.lateNotice(dhuhr))
        queue.dismiss(.silent(fajr))
        #expect(queue == self.queue(.lateNotice(fajr), .silent(dhuhr)))
    }

    @Test(arguments: [0.0, 60])
    func keepsASilentAlertShownOnTime(delay: TimeInterval) {
        var queue = queue(.silent(dhuhr))
        let shown = dhuhr.time.addingTimeInterval(delay)
        queue.show(.silent(dhuhr), at: shown)
        #expect(queue.current == .silent(dhuhr))
        queue.show(.silent(dhuhr), at: shown.addingTimeInterval(29))
        #expect(queue.current == .silent(dhuhr))
        queue.expireSilentAlerts(at: shown.addingTimeInterval(29))
        #expect(queue.current == .silent(dhuhr))
    }

    @Test func turnsASilentAlertFirstShownLateIntoANotice() {
        var queue = queue(.silent(dhuhr))
        queue.show(.silent(dhuhr), at: dhuhr.time.addingTimeInterval(61))
        #expect(queue.current == .lateNotice(dhuhr))
        queue.dismiss(.lateNotice(dhuhr))
        #expect(queue.current == nil)
    }

    @Test func turnsASilentAlertLeftOnScreenBySleepIntoANotice() {
        var queue = queue(.silent(dhuhr))
        queue.show(.silent(dhuhr), at: dhuhr.time)
        queue.expireSilentAlerts(at: dhuhr.time.addingTimeInterval(600))
        #expect(queue.current == .lateNotice(dhuhr))
    }

    @Test func ordersExpiredSilentAlertsByPrayerTime() {
        var queue = queue(.lateNotice(asr), .silent(dhuhr), .silent(fajr))
        queue.expireSilentAlerts(at: asr.time.addingTimeInterval(600))
        #expect(queue == self.queue(.lateNotice(fajr), .lateNotice(dhuhr), .lateNotice(asr)))
    }

    @Test func expiresOnlySilentAlertsThatAreLate() {
        var queue = queue(.silent(dhuhr), .silent(asr))
        queue.show(.silent(dhuhr), at: asr.time)
        #expect(queue.current == .silent(asr))
        queue.dismiss(.silent(asr))
        #expect(queue.current == .lateNotice(dhuhr))
    }

    @Test func leavesTheAdhanInFrontWhenSilentAlertsExpire() {
        var queue = queue(.silent(dhuhr), .adhan(asr))
        queue.expireSilentAlerts(at: asr.time.addingTimeInterval(600))
        #expect(queue.current == .adhan(asr))
        queue.dismiss(.adhan(asr))
        #expect(queue.current == .lateNotice(dhuhr))
    }

    @Test func replacesAPlayingAdhan() {
        var queue = queue(.adhan(dhuhr), .adhan(asr))
        #expect(queue.current == .adhan(asr))
        queue.dismiss(.adhan(dhuhr))
        #expect(queue.current == .adhan(asr))
        queue.dismiss(.adhan(asr))
        #expect(queue.current == nil)
    }
}
