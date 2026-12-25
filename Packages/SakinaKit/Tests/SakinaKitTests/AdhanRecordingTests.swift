import Foundation
import SakinaKit
import Testing

struct AdhanRecordingTests {
    private static let adhanFolder = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../../../boringNotch/Sakina/Resources/Adhan")
        .standardizedFileURL

    @Test(arguments: [(AdhanVoice.ahmedBukhari, "adhan-fajr-ahmed-bukhari"), (.anasSahloul, "adhan-fajr-anas-sahloul")])
    func fajrPlaysTheFajrAdhan(voice: AdhanVoice, fileName: String) {
        #expect(AdhanRecording(voice: voice, prayer: .fajr).fileName == fileName)
    }

    @Test(arguments: [SakinaPrayer.dhuhr, .asr, .maghrib, .isha])
    func otherPrayersPlayTheRegularAdhanInTheSameVoice(prayer: SakinaPrayer) {
        #expect(AdhanRecording(voice: .ahmedBukhari, prayer: prayer).fileName == "adhan-ahmed-bukhari")
        #expect(AdhanRecording(voice: .anasSahloul, prayer: prayer).fileName == "adhan-anas-sahloul")
    }

    @Test func everyRecordingShipsAndNoOtherDoes() throws {
        let expected = AdhanVoice.allCases.flatMap { voice in
            [SakinaPrayer.fajr, .dhuhr].map { AdhanRecording(voice: voice, prayer: $0).fileName + ".mp3" }
        }
        let shipped = try FileManager.default.contentsOfDirectory(atPath: Self.adhanFolder.path)
            .filter { $0.hasSuffix(".mp3") }
        #expect(Set(shipped) == Set(expected))
    }
}
