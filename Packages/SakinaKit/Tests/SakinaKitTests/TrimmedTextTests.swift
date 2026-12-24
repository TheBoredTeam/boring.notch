import SakinaKit
import Testing

struct TrimmedTextTests {
    @Test(arguments: ["", " ", "\n\t \u{00A0}", "\u{200F}", " \u{200E}\u{061C}\n"])
    func textWithNothingToSeeIsBlank(text: String) {
        #expect(text.trimmedOrNil == nil)
    }

    @Test(arguments: [
        (" صدقة\n", "صدقة"),
        ("\nسُبْحَانَ اللَّهِ\n  وَبِحَمْدِهِ \n\n", "سُبْحَانَ اللَّهِ\n  وَبِحَمْدِهِ"),
        ("\"a\" -- b", "\"a\" -- b"),
    ])
    func onlyTheEndsAreTrimmed(text: String, expected: String) {
        #expect(text.trimmedOrNil.map { Array($0.unicodeScalars) } == Array(expected.unicodeScalars))
    }
}
