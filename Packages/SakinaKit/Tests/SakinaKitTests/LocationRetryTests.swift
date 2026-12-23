import SakinaKit
import Testing

struct LocationRetryTests {
    @Test func waitsLongerAfterEachFailureUpToAQuarterHour() {
        var retry = LocationRetry()
        let delays = (0..<5).map { _ in retry.delayAfterFailure() }
        #expect(delays == [.seconds(60), .seconds(300), .seconds(900), .seconds(900), .seconds(900)])
    }

    @Test func startsOverAfterAReset() {
        var retry = LocationRetry()
        _ = retry.delayAfterFailure()
        _ = retry.delayAfterFailure()
        retry.reset()
        #expect(retry.delayAfterFailure() == .seconds(60))
    }

    @Test func checksAgainEveryHourAfterASuccess() {
        var retry = LocationRetry()
        _ = retry.delayAfterFailure()
        _ = retry.delayAfterFailure()
        #expect(retry.delayAfterSuccess() == .seconds(3600))
        #expect(retry.delayAfterSuccess() == .seconds(3600))
        #expect(retry.delayAfterFailure() == .seconds(60))
    }
}
