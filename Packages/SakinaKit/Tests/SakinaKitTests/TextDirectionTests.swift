import SakinaKit
import Testing

struct TextDirectionTests {
    @Test(arguments: [
        ("يا طيبة", TextDirection.rightToLeft),
        ("שלום עולם", .rightToLeft),
        ("Hello world", .leftToRight),
        ("Привет", .leftToRight),
        ("日本語", .leftToRight),
        ("123 - طلع البدر", .rightToLeft),
        ("١٢٣ Hello", .leftToRight),
        ("(«طلع البدر»)", .rightToLeft),
        ("\u{064E}Hello", .leftToRight),
        ("🎵 طلع البدر", .rightToLeft),
        ("🎵 Hello", .leftToRight),
        ("طلع البدر - Maher Zain", .rightToLeft),
        ("Maher Zain - طلع البدر", .leftToRight),
        ("\u{200F}Hello", .rightToLeft),
    ])
    func followsTheFirstStrongCharacter(text: String, expected: TextDirection) {
        #expect(TextDirection.firstStrong(in: text) == expected)
    }

    @Test(arguments: ["", "   ", "123 - 456", "١٢٣", "🎵!"])
    func isUnknownWithoutAStrongCharacter(text: String) {
        #expect(TextDirection.firstStrong(in: text) == nil)
    }
}
