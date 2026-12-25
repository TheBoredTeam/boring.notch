import CoreMedia
import Foundation
import SakinaKit
import Testing

struct StreamTimeTests {
    @Test func everyBundledStartSurvivesASeek() {
        var starts = 0
        var moved = 0
        for reciter in Recitations.reciters {
            for surah in 1...114 {
                for entry in Recitations.timing(reciter: reciter.id, surah: surah) ?? [] {
                    starts += 1
                    if StreamTime.time(of: entry.start).seconds != entry.start { moved += 1 }
                }
            }
        }
        #expect(starts > 100_000)
        #expect(moved == 0)
    }

    @Test(arguments: [(0.0004, 0), (0.0006, 1), (31, 31_000), (1.9999, 2000)] as [(Double, Int64)])
    func roundsToWholeMilliseconds(place: Double, milliseconds: Int64) {
        #expect(StreamTime.time(of: place) == CMTime(value: milliseconds, timescale: 1000))
    }
}
