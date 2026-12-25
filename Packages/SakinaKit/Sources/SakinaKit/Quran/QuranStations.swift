import Foundation

public struct QuranStation: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable {
        case stream(URL), page(URL)
    }

    public let id: String
    public let name, detail: LocalizedPair
    public let source: Source
}

extension QuranStation: Decodable {
    private enum CodingKeys: CodingKey {
        case id, name, detail, stream, page
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(LocalizedPair.self, forKey: .name)
        detail = try values.decode(LocalizedPair.self, forKey: .detail)
        if let stream = try values.decodeIfPresent(URL.self, forKey: .stream) {
            source = .stream(stream)
        } else {
            source = .page(try values.decode(URL.self, forKey: .page))
        }
    }
}

public enum QuranStations {
    public static let all: [QuranStation] = bundledContent("stations")
}
