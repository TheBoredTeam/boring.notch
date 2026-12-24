import CryptoKit
import Foundation
@testable import SakinaKit
import Testing

struct BundledContentTests {
    @Test(arguments: [
        ("adhkar", "7ef939c97da6cc8deecc3befd5c58d36d0dd3e9a42bf23411d7dbd9e0c68cdf6"),
        ("quran-pages", "5b3ac2dd62544df0cf9bec24252b1d589ff42ccb668e8bda5306de015ffbc644"),
    ])
    func theContentChangesOnlyThroughTheGeneratorAndANewReview(name: String, sha256: String) throws {
        let digest = SHA256.hash(data: try bundledJSON(name))
        #expect(digest.map { String(format: "%02x", $0) }.joined() == sha256)
    }
}
