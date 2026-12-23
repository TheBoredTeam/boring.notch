import Foundation
import SakinaKit
import Testing

struct PrayerTimeTextTests {
    private let afternoon = Date(timeIntervalSince1970: 1_800_018_420)
    private let cairo = TimeZone(identifier: "Africa/Cairo")!

    private func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private func text(_ language: String, _ region: String) -> PrayerTimeText {
        PrayerTimeText(language: language, region: Locale(identifier: region), timeZone: cairo)
    }

    @Test(arguments: [
        ("en", "en_US", "3:07 PM", "3:07"),
        ("en", "en_GB", "15:07", "15:07"),
        ("en", "en_US@hours=h23", "15:07", "15:07"),
        ("en", "en_GB@hours=h12", "3:07 PM", "3:07"),
        ("ar", "ar_EG", "٣:٠٧ م", "٣:٠٧"),
        ("ar", "en_EG", "٣:٠٧ م", "٣:٠٧"),
        ("ar", "en_US", "٣:٠٧ م", "٣:٠٧"),
        ("ar", "ar_AE", "3:07 م", "3:07"),
        ("ar", "ar_EG@hours=h23", "١٥:٠٧", "١٥:٠٧"),
    ])
    func followsTheHourCycle(language: String, region: String, full: String, short: String) {
        let text = text(language, region)
        #expect(normalized(text.time(afternoon)) == full)
        #expect(normalized(text.shortTime(afternoon)) == short)
    }

    @Test func usesTheLocationTimeZone() {
        let tokyo = PrayerTimeText(
            language: "en", region: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "Asia/Tokyo")!
        )
        #expect(tokyo.time(afternoon) == "22:07")
    }

    @Test func countsDown() {
        #expect(text("en", "en_US").countdown(6130) == "01:42:10")
        #expect(text("en", "en_US").countdown(0.4) == "00:00:01")
        #expect(text("en", "en_US").countdown(-5) == "00:00:00")
        #expect(text("ar", "ar_EG").countdown(6130) == "٠١:٤٢:١٠")
    }
}
