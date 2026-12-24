import SakinaKit
import Testing

struct LocalizedPairTests {
    @Test(arguments: [("ar", "الفاتحة"), ("ar-EG", "الفاتحة"), ("en", "Al-Fatiha"), ("fr", "Al-Fatiha")])
    func onlyArabicReadsTheArabicText(language: String, expected: String) {
        let pair = LocalizedPair(ar: "الفاتحة", en: "Al-Fatiha")
        #expect(pair.text(in: language) == expected)
    }
}
