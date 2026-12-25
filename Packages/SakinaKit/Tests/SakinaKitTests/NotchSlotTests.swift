import Foundation
import SakinaKit
import Testing

struct NotchSlotTests {
    private let main = NotchScreen(id: "main")
    private let openMain = NotchScreen(id: "main", isOpen: true)

    private let music = NotchRequest(id: "music", priority: .nowPlaying, places: [.wings], visibility: .unlessNotchHidden)
    private let adhan = NotchRequest(id: "adhan", priority: .adhan, places: [.wings, .header], blocksHoverOpen: true)
    private let hud = NotchRequest(
        id: "hud", priority: .hud, places: [.row], lifetime: .seconds(1.5), whenBlocked: .skip, blocksHoverOpen: true
    )
    private let power = NotchRequest(
        id: "power", priority: .system, places: [.wings], lifetime: .seconds(3), whenBlocked: .skip
    )
    private let title = NotchRequest(
        id: "title", priority: .nowPlaying, places: [.row], lifetime: .seconds(5), whenBlocked: .skip,
        blocksHoverOpen: true
    )
    private let dhikr = NotchRequest(
        id: "dhikr", priority: .reminder, places: [.row], lifetime: .seconds(8), whenBlocked: .skip,
        visibility: .neverInFullScreen
    )
    private let lateNotice = NotchRequest(
        id: "late", priority: .adhan, places: [.wings, .header], lifetime: .seconds(30)
    )
    private let timer = NotchRequest(id: "timer", priority: .timer, places: [.wings])

    private func task(_ id: NotchActivityID = "task", until: Date? = nil) -> NotchRequest {
        NotchRequest(
            id: id, priority: .timely, places: [.wings, .row], lifetime: .seconds(30), whenBlocked: .wait(until: until)
        )
    }

    private func slot(_ requests: NotchRequest...) -> NotchSlot {
        var slot = NotchSlot()
        requests.forEach { slot.post($0, at: at(0)) }
        return slot
    }

    private func at(_ seconds: TimeInterval) -> NotchMoment {
        NotchMoment(date: date(seconds), awakeTime: 1_000 + seconds)
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    @Test func theHighestLevelTakesTheWings() {
        var slot = NotchSlot()
        for priority in NotchPriority.allCases.reversed() {
            slot.post(NotchRequest(id: .init(rawValue: "\(priority)"), priority: priority, places: [.wings]), at: at(0))
        }
        let expected = ["system", "hud", "adhan", "timely", "notice", "nowPlaying", "timer", "status", "companion", "reminder"]
        for name in expected {
            _ = slot.update(screens: [main], at: at(0))
            #expect(slot.layout(on: main).wings?.rawValue == name)
            slot.withdraw(.init(rawValue: name))
        }
        #expect(slot.layout(on: main).wings == nil)
    }

    @Test func anInterruptedActivityComesBack() {
        var slot = slot(music)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("music")])
        slot.post(adhan, at: at(10))
        #expect(slot.update(screens: [main], at: at(10)) == [.shown("adhan")])
        #expect(slot.layout(on: main).wings == "adhan")
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(20)) == [.shown("music")])
        #expect(slot.layout(on: main).wings == "music")
    }

    @Test func anActivityWithdrawnWhileCoveredStaysAway() {
        var slot = slot(music, adhan)
        _ = slot.update(screens: [main], at: at(0))
        slot.withdraw("music")
        #expect(slot.update(screens: [main], at: at(1)).isEmpty)
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(2)).isEmpty)
        #expect(slot.layout(on: main).wings == nil)
    }

    @Test func aTaskAlertWaitsForTheAdhanAndGetsItsFullTime() {
        var slot = slot(task())
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("task")])
        slot.post(adhan, at: at(10))
        #expect(slot.update(screens: [main], at: at(10)) == [.shown("adhan")])
        #expect(slot.update(screens: [main], at: at(100)).isEmpty)
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(200)) == [.shown("task")])
        #expect(slot.delayUntilNextChange(at: at(200)) == 30)
        #expect(slot.update(screens: [main], at: at(229)).isEmpty)
        #expect(slot.update(screens: [main], at: at(230)) == [.ended("task", .expired)])
    }

    @Test func aTaskThatEndedWhileWaitingIsDropped() {
        var slot = slot(adhan, task(until: date(60)))
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("adhan")])
        #expect(slot.delayUntilNextChange(at: at(0)) == 60)
        #expect(slot.update(screens: [main], at: at(59)).isEmpty)
        #expect(slot.update(screens: [main], at: at(60)) == [.ended("task", .waitedTooLong)])
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(200)).isEmpty)
        #expect(slot.layout(on: main).wings == nil)
    }

    @Test func aTaskThatEndedIsNotShownByALateUpdate() {
        var slot = slot(adhan, task(until: date(60)))
        _ = slot.update(screens: [main], at: at(0))
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(200)) == [.ended("task", .waitedTooLong)])
    }

    @Test func untilDoesNotCutAVisibleAlert() {
        var slot = NotchSlot()
        slot.post(task(until: date(60)), at: at(50))
        #expect(slot.update(screens: [main], at: at(50)) == [.shown("task")])
        #expect(slot.delayUntilNextChange(at: at(50)) == 30)
        #expect(slot.update(screens: [main], at: at(60)).isEmpty)
        #expect(slot.update(screens: [main], at: at(79)).isEmpty)
        #expect(slot.update(screens: [main], at: at(80)) == [.ended("task", .expired)])
    }

    @Test func timelyAlertsShowInOrder() {
        var slot = slot(task("a"), task("b"))
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("a")])
        slot.post(task("b"), at: at(5))
        #expect(slot.update(screens: [main], at: at(5)).isEmpty)
        #expect(slot.layout(on: main).wings == "a")
        #expect(slot.update(screens: [main], at: at(30)) == [.ended("a", .expired), .shown("b")])
        #expect(slot.layout(on: main).wings == "b")
        #expect(slot.update(screens: [main], at: at(60)) == [.ended("b", .expired)])
    }

    @Test func aTimelyAlertPostedAgainKeepsItsPlace() {
        var slot = slot(task("a"), task("b"))
        _ = slot.update(screens: [main], at: at(0))
        slot.post(task("a"), at: at(5))
        #expect(slot.update(screens: [main], at: at(5)) == [.shown("a")])
        #expect(slot.layout(on: main).wings == "a")
        #expect(slot.delayUntilNextChange(at: at(5)) == 30)
    }

    @Test func elsewhereTheNewestWins() {
        var slot = slot(NotchRequest(id: "old", priority: .system, places: [.wings]))
        slot.post(NotchRequest(id: "new", priority: .system, places: [.wings]), at: at(1))
        #expect(slot.layout(on: main).wings == "new")
        slot.post(NotchRequest(id: "old", priority: .system, places: [.wings]), at: at(2))
        #expect(slot.layout(on: main).wings == "old")
    }

    @Test func aPlayingPlayerBeatsANewerPausedOne() {
        let radio = NotchRequest(id: "radio", priority: .nowPlaying, places: [.wings])
        let paused = NotchRequest(id: "music", priority: .nowPlaying, places: [.wings], isActive: false)
        #expect(slot(radio, paused).layout(on: main).wings == "radio")
    }

    @Test func postingAgainRestartsTheTime() {
        var slot = slot(hud)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("hud")])
        slot.post(hud, at: at(1))
        #expect(slot.update(screens: [main], at: at(1)) == [.shown("hud")])
        #expect(slot.update(screens: [main], at: at(2)).isEmpty)
        #expect(slot.layout(on: main).row == "hud")
        #expect(slot.delayUntilNextChange(at: at(2)) == 0.5)
        #expect(slot.update(screens: [main], at: at(2.5)) == [.ended("hud", .expired)])
        #expect(slot.layout(on: main).row == nil)
    }

    @Test func aSkippedRequestNeverComesBack() {
        var slot = slot(adhan, dhikr)
        #expect(slot.update(screens: [main], at: at(0)) == [.ended("dhikr", .skipped), .shown("adhan")])
        slot.withdraw("adhan")
        #expect(slot.update(screens: [main], at: at(1)).isEmpty)
        #expect(slot.layout(on: main).row == nil)
    }

    @Test func aCoveredSkipRequestEnds() {
        var slot = slot(power)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("power")])
        slot.post(NotchRequest(id: "airdrop", priority: .system, places: [.wings]), at: at(1))
        #expect(slot.update(screens: [main], at: at(1)) == [.ended("power", .skipped), .shown("airdrop")])
    }

    @Test func aRowWithWingsNeedsBoth() {
        #expect(slot(task()).layout(on: main).row == "task")
        let layout = slot(task(), adhan).layout(on: main)
        #expect(layout.wings == "adhan")
        #expect(layout.row == nil)
    }

    @Test func theVolumeBarCoversATaskRowWithoutCoveringTheTask() {
        var slot = slot(task())
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("task")])
        slot.post(hud, at: at(10))
        #expect(slot.update(screens: [main], at: at(10)) == [.shown("hud")])
        #expect(slot.layout(on: main).wings == "task")
        #expect(slot.layout(on: main).row == "hud")
        #expect(slot.update(screens: [main], at: at(11.5)) == [.ended("hud", .expired)])
        #expect(slot.layout(on: main).row == "task")
        #expect(slot.update(screens: [main], at: at(30)) == [.ended("task", .expired)])
    }

    @Test(arguments: [NotchPriority.timely, .adhan, .hud, .system])
    func alertsKeepTheRowClear(_ priority: NotchPriority) {
        let alert = NotchRequest(id: "alert", priority: priority, places: [.wings])
        #expect(slot(title, alert).layout(on: main).row == nil)
        #expect(slot(dhikr, alert).layout(on: main).row == nil)
    }

    @Test func aNoticeLeavesTheRow() {
        let notice = NotchRequest(id: "notice", priority: .notice, places: [.wings])
        #expect(slot(title, notice).layout(on: main).row == "title")
        #expect(slot(dhikr, notice).layout(on: main).row == "dhikr")
    }

    @Test func runningTimerSharesWithMusic() {
        var slot = slot(timer, music)
        #expect(slot.layout(on: main).wings == "music")
        #expect(slot.layout(on: main).sharedTimer == "timer")
        #expect(Set(slot.update(screens: [main], at: at(0)).map(\.shownID)) == ["music", "timer"])
        slot.post(NotchRequest(id: "timer", priority: .timer, places: [.wings], isActive: false), at: at(1))
        #expect(slot.layout(on: main).wings == "music")
        #expect(slot.layout(on: main).sharedTimer == nil)
    }

    @Test func nothingElseSharesTheWings() {
        let notice = NotchRequest(id: "notice", priority: .notice, places: [.wings])
        for winner in [adhan, task(), notice] {
            let layout = slot(timer, winner).layout(on: main)
            #expect(layout.wings == winner.id)
            #expect(layout.sharedTimer == nil)
        }
        #expect(slot(timer).layout(on: main).sharedTimer == nil)
        let status = NotchRequest(id: "status", priority: .status, places: [.wings])
        #expect(slot(status, music).layout(on: main).sharedTimer == nil)
    }

    @Test func theOpenNotchUsesTheHeader() {
        let layout = slot(power, adhan, title).layout(on: openMain)
        #expect(layout.header == "adhan")
        #expect(layout.wings == nil)
        #expect(layout.row == nil)
        #expect(slot(power, adhan).layout(on: main).header == nil)
    }

    @Test func openingTheNotchDoesNotRestartAnAlert() {
        var slot = slot(lateNotice)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("late")])
        #expect(slot.update(screens: [openMain], at: at(10)).isEmpty)
        #expect(slot.layout(on: openMain).header == "late")
        #expect(slot.update(screens: [main], at: at(20)).isEmpty)
        #expect(slot.delayUntilNextChange(at: at(20)) == 10)
        #expect(slot.update(screens: [main], at: at(30)) == [.ended("late", .expired)])
    }

    @Test(arguments: [
        (NotchRequest.Visibility.always, false, false, true),
        (.always, false, true, true),
        (.always, true, false, true),
        (.always, true, true, true),
        (.unlessNotchHidden, false, false, true),
        (.unlessNotchHidden, false, true, true),
        (.unlessNotchHidden, true, false, false),
        (.unlessNotchHidden, true, true, false),
        (.neverInFullScreen, false, false, true),
        (.neverInFullScreen, false, true, false),
        (.neverInFullScreen, true, false, false),
        (.neverInFullScreen, true, true, false),
    ])
    func hiddenAndFullScreenFollowVisibility(
        _ visibility: NotchRequest.Visibility, isHidden: Bool, isFullScreen: Bool, isShown: Bool
    ) {
        let request = NotchRequest(id: "it", priority: .status, places: [.wings], visibility: visibility)
        let screen = NotchScreen(id: "main", isNotchHidden: isHidden, isFullScreen: isFullScreen)
        #expect(slot(request).layout(on: screen).wings == (isShown ? "it" : nil))
    }

    @Test func screensDecideSeparately() {
        let fullScreen = NotchScreen(id: "full", isNotchHidden: true, isFullScreen: true)
        var slot = slot(music)
        #expect(slot.update(screens: [fullScreen, main], at: at(0)) == [.shown("music")])
        #expect(slot.layout(on: fullScreen).wings == nil)
        #expect(slot.layout(on: main).wings == "music")
        #expect(slot.update(screens: [fullScreen, main], at: at(1)).isEmpty)
    }

    @Test func anAlertSurvivesANewDisplay() {
        let second = NotchScreen(id: "second")
        var slot = slot(lateNotice)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("late")])
        #expect(slot.update(screens: [main, second], at: at(10)).isEmpty)
        #expect(slot.layout(on: main).wings == "late")
        #expect(slot.layout(on: second).wings == "late")
        #expect(slot.update(screens: [second], at: at(20)).isEmpty)
        #expect(slot.update(screens: [second], at: at(30)) == [.ended("late", .expired)])
    }

    @Test func withoutAScreenOnlyWaitingRequestsRemain() {
        var slot = slot(dhikr, lateNotice)
        #expect(slot.update(screens: [], at: at(0)) == [.ended("dhikr", .skipped)])
        #expect(slot.delayUntilNextChange(at: at(0)) == nil)
        #expect(slot.update(screens: [main], at: at(100)) == [.shown("late")])
        #expect(slot.update(screens: [main], at: at(129)).isEmpty)
        #expect(slot.update(screens: [main], at: at(130)) == [.ended("late", .expired)])
    }

    @Test func sleepDoesNotUseUpAnAlert() {
        var slot = slot(lateNotice)
        _ = slot.update(screens: [main], at: at(0))
        #expect(slot.delayUntilNextChange(at: at(10)) == 20)
        let afterSleep = NotchMoment(date: at(10).date.addingTimeInterval(3_600), awakeTime: at(10).awakeTime)
        #expect(slot.update(screens: [main], at: afterSleep).isEmpty)
        #expect(slot.layout(on: main).wings == "late")
        #expect(slot.delayUntilNextChange(at: afterSleep) == 20)
    }

    @Test func aLockedScreenConsidersOnlyItsList() {
        var slot = slot(task(), music)
        let locked = NotchScreen(id: "main", isLocked: true, allowedWhileLocked: ["music"])
        #expect(slot.layout(on: locked).wings == "music")
        #expect(slot.layout(on: locked).row == nil)
        #expect(slot.layout(on: NotchScreen(id: "main", isLocked: true)).wings == nil)
        #expect(slot.update(screens: [locked], at: at(0)) == [.shown("music")])
        #expect(slot.update(screens: [main], at: at(50)) == [.shown("task")])
        #expect(slot.delayUntilNextChange(at: at(50)) == 30)
    }

    @Test func hoverIsBlockedOnlyByWhatIsVisible() {
        #expect(slot(adhan).layout(on: main).blocksHoverOpen)
        #expect(slot(title).layout(on: main).blocksHoverOpen)
        #expect(!slot(music).layout(on: main).blocksHoverOpen)
        let quietAdhan = NotchRequest(id: "adhan", priority: .adhan, places: [.wings])
        #expect(!slot(title, quietAdhan).layout(on: main).blocksHoverOpen)
        #expect(!slot(adhan, power).layout(on: main).blocksHoverOpen)
    }

    @Test func theVolumeBarTakesTheRowUnderTheAdhan() {
        var slot = slot(adhan)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("adhan")])
        slot.post(hud, at: at(10))
        #expect(slot.update(screens: [main], at: at(10)) == [.shown("hud")])
        #expect(slot.layout(on: main).wings == "adhan")
        #expect(slot.layout(on: main).row == "hud")
        #expect(slot.update(screens: [main], at: at(11.5)) == [.ended("hud", .expired)])
        #expect(slot.layout(on: main).wings == "adhan")
        #expect(slot.layout(on: main).row == nil)
    }

    @Test func theAdhanReturnsAfterTheInlineBar() {
        let inlineBar = NotchRequest(
            id: "hud", priority: .hud, places: [.wings], lifetime: .seconds(1.5), whenBlocked: .skip,
            blocksHoverOpen: true
        )
        var slot = slot(adhan)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("adhan")])
        slot.post(inlineBar, at: at(10))
        #expect(slot.update(screens: [main], at: at(10)) == [.shown("hud")])
        #expect(slot.layout(on: main).wings == "hud")
        #expect(slot.update(screens: [main], at: at(11.5)) == [.ended("hud", .expired), .shown("adhan")])
        #expect(slot.layout(on: main).wings == "adhan")
    }

    @Test func openingTheNotchCoversAnAlertWithoutAHeader() {
        var slot = slot(task())
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("task")])
        #expect(slot.update(screens: [openMain], at: at(10)).isEmpty)
        #expect(slot.layout(on: openMain).header == nil)
        #expect(slot.delayUntilNextChange(at: at(10)) == nil)
        #expect(slot.update(screens: [main], at: at(100)) == [.shown("task")])
        #expect(slot.delayUntilNextChange(at: at(100)) == 30)
        #expect(slot.update(screens: [main], at: at(129)).isEmpty)
        #expect(slot.update(screens: [main], at: at(130)) == [.ended("task", .expired)])
    }

    @Test func nothingDueMeansNoDelay() {
        #expect(NotchSlot().delayUntilNextChange(at: at(0)) == nil)
        var slot = slot(music, adhan)
        #expect(slot.delayUntilNextChange(at: at(0)) == nil)
        _ = slot.update(screens: [main], at: at(0))
        #expect(slot.delayUntilNextChange(at: at(0)) == nil)
    }

    @Test func alertsWithoutTimeStillLetTheUpdateFinish() {
        let instant = NotchRequest(id: "instant", priority: .system, places: [.wings], lifetime: .seconds(0))
        var slot = slot(music, instant)
        #expect(slot.update(screens: [main], at: at(0)) == [.shown("instant"), .ended("instant", .expired), .shown("music")])
    }
}

private extension NotchEvent {
    var shownID: NotchActivityID? {
        guard case .shown(let id) = self else { return nil }
        return id
    }
}
