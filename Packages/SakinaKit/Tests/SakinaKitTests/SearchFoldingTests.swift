import SakinaKit
import Testing

struct SearchFoldingTests {
    private func matches(_ query: String, _ name: String) -> Bool {
        SearchFolding.fold(name).contains(SearchFolding.fold(query))
    }

    @Test(arguments: [
        ("اسيوط", "أسيوط"),
        ("الاسكندرية", "الإسكندرية"),
        ("عمان", "عمّان"),
        ("امل", "آمل"),
        ("ٱلرياض", "الرياض"),
        ("مكه المكرمه", "مكة المكرمة"),
        ("مرسي", "مرسى مطروح"),
        ("القاهرة", "القـــاهِرَة"),
        ("أسيوط", "اسيوط"),
    ])
    func matchesArabicSpellings(query: String, name: String) {
        #expect(matches(query, name))
    }

    @Test(arguments: [
        ("istanbul", "İstanbul"),
        ("igdir", "Iğdır"),
        ("CAIRO", "Cairo"),
        ("sanliurfa", "Şanlıurfa"),
    ])
    func matchesLatinCaseAndDiacritics(query: String, name: String) {
        #expect(matches(query, name))
    }

    @Test func keepsDifferentNamesApart() {
        #expect(!matches("حمص", "حماة"))
    }
}
