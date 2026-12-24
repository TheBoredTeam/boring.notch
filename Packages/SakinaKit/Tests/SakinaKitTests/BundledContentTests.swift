import CryptoKit
import Foundation
@testable import SakinaKit
import Testing

struct BundledContentTests {
    @Test(arguments: [
        ("adhkar", "b3ddf5866eb46155b60ade5fd9356d829a3848f42dbb92315084eae8ae9f5b17"),
        ("quran-pages", "68feca149095f2d4b68962a3f59e2a198acb47d0612968f178229f52cba0c297"),
    ])
    func theContentChangesOnlyThroughTheGeneratorAndANewReview(name: String, sha256: String) throws {
        let digest = SHA256.hash(data: try bundledJSON(name))
        #expect(digest.map { String(format: "%02x", $0) }.joined() == sha256)
    }
}
