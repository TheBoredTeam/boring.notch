import Foundation
@testable import SakinaKit
import Testing

struct QuranStationsTests {
    private let stations = QuranStations.all

    @Test func stationsPlayOrOpenAsDecided() {
        #expect(stations.prefix(7).map(\.id) == [
            "cairo", "jordan", "algeria", "sharjah", "qatar", "saudi-arabia", "kuwait",
        ])
        for station in stations.prefix(5) + stations.dropFirst(7) {
            guard case .stream = station.source else {
                Issue.record("\(station.id) does not play")
                continue
            }
        }
        #expect(stations[5].source == .page(URL(string: "https://radioplus.sba.sa/ar/live/4")!))
        guard case .page(let kuwait) = stations[6].source else {
            Issue.record("Kuwait does not open its page")
            return
        }
        #expect(kuwait.absoluteString.hasPrefix("https://51.com.kw/radio-live/371/%D8"))
        #expect(stations.dropFirst(7).map(\.name) == Recitations.reciters.map(\.name))
        #expect(stations.dropFirst(7).first?.id == "reciter-mahmoud-husary")
        #expect(Set(stations.map(\.id)).count == 32)
    }

    @Test func everyAddressIsHTTPS() {
        for station in stations {
            switch station.source {
            case .stream(let url), .page(let url):
                #expect(url.scheme == "https", "\(station.id)")
            }
        }
        for reciter in Recitations.reciters {
            #expect(reciter.audioURL(surah: 1).scheme == "https", "\(reciter.id)")
        }
    }
}
