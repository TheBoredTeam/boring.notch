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

    @Test(arguments: [
        ("en", "en_US", ["12 AM", "9 AM", "12 PM", "11 PM"]),
        ("en", "en_GB", ["00:00", "09:00", "12:00", "23:00"]),
        ("en", "en_US@hours=h23", ["00:00", "09:00", "12:00", "23:00"]),
        ("ar", "ar_EG", ["١٢ ص", "٩ ص", "١٢ م", "١١ م"]),
        ("ar", "en_US", ["١٢ ص", "٩ ص", "١٢ م", "١١ م"]),
        ("ar", "ar_AE", ["12 ص", "9 ص", "12 م", "11 م"]),
        ("ar", "ar_EG@hours=h23", ["٠٠:٠٠", "٠٩:٠٠", "١٢:٠٠", "٢٣:٠٠"]),
    ])
    func namesTheHoursOfTheDay(language: String, region: String, expected: [String]) {
        let text = text(language, region)
        #expect([0, 9, 12, 23].map { normalized(text.hour($0)) } == expected)
        #expect(Set((0..<24).map(text.hour)).count == 24)
    }

    @Test func usesTheLocationTimeZone() {
        let tokyo = PrayerTimeText(
            language: "en", region: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "Asia/Tokyo")!
        )
        #expect(tokyo.time(afternoon) == "22:07")
    }

    @Test func writesAPlaceInARecording() {
        #expect([0, 31.9, 673.1, 7384, -1, .nan].map(text("en", "en_US").playbackTime)
            == ["0:00", "0:31", "11:13", "2:03:04", "0:00", "0:00"])
        #expect([31, 673, 7384].map(text("ar", "ar_EG").playbackTime) == ["٠:٣١", "١١:١٣", "٢:٠٣:٠٤"])
        #expect(text("ar", "ar_AE").playbackTime(31) == "0:31")
    }

    @Test func countsDown() {
        #expect(text("en", "en_US").countdown(6130) == "01:42:10")
        #expect(text("en", "en_US").countdown(0.4) == "00:00:01")
        #expect(text("en", "en_US").countdown(-5) == "00:00:00")
        #expect(text("ar", "ar_EG").countdown(6130) == "٠١:٤٢:١٠")
    }

    @Test(arguments: [
        ("en", "en_US", "604", "1200"),
        ("en", "ar_EG", "604", "1200"),
        ("ar", "ar_EG", "٦٠٤", "١٢٠٠"),
        ("ar", "en_US", "٦٠٤", "١٢٠٠"),
        ("ar", "ar_AE", "604", "1200"),
    ])
    func writesPlainNumbers(language: String, region: String, page: String, large: String) {
        let text = text(language, region)
        #expect(text.number(604) == page)
        #expect(text.number(1200) == large)
    }

    @Test(arguments: [
        ("ar", "ar_EG", "أحمد ٣/ ٤٠٦ و ٤٠٧"),
        ("ar", "en_US", "أحمد ٣/ ٤٠٦ و ٤٠٧"),
        ("ar", "ar_AE", "أحمد 3/ 406 و 407"),
        ("en", "ar_EG", "أحمد 3/ 406 و 407"),
    ])
    func writesTheDigitsOfAText(language: String, region: String, expected: String) {
        #expect(text(language, region).digits(in: "أحمد 3/ 406 و 407") == expected)
    }

    @Test func leavesTheRestOfATextAlone() {
        let arabic = text("ar", "ar_EG")
        #expect(arabic.digits(in: "الطبراني") == "الطبراني")
        #expect(arabic.digits(in: "") == "")
        #expect(arabic.digits(in: "007") == "٠٠٧")
    }
}
