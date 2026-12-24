import SakinaKit
import Testing

struct TasbeehTests {
    private func tap(_ tasbeeh: inout Tasbeeh, times: Int) {
        for _ in 0..<times { tasbeeh.tap() }
    }

    @Test func ringStartsAgainAfterTheTarget() {
        var tasbeeh = Tasbeeh(target: .thirtyThree)
        tap(&tasbeeh, times: 33)
        #expect(tasbeeh.count == 33)
        #expect(tasbeeh.total == 33)
        tasbeeh.tap()
        #expect(tasbeeh.count == 1)
        #expect(tasbeeh.total == 34)

        var lowered = Tasbeeh(target: .hundred)
        tap(&lowered, times: 40)
        lowered.target = .thirtyThree
        #expect(lowered.count == 40)
        lowered.tap()
        #expect(lowered.count == 1)
        #expect(lowered.total == 41)
    }

    @Test func withoutATargetTheRingKeepsCounting() {
        var tasbeeh = Tasbeeh(target: .none)
        tap(&tasbeeh, times: 101)
        #expect(tasbeeh.count == 101)
        #expect(tasbeeh.total == 101)
    }

    @Test func resetKeepsTheTotal() {
        var tasbeeh = Tasbeeh(target: .hundred)
        tap(&tasbeeh, times: 5)
        tasbeeh.reset()
        #expect(tasbeeh.count == 0)
        #expect(tasbeeh.total == 5)
        #expect(tasbeeh.target == .hundred)
    }
}
