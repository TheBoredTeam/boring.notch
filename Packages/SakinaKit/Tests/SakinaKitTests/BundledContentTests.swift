import CryptoKit
import Foundation
@testable import SakinaKit
import Testing

struct BundledContentTests {
    @Test(arguments: [
        ("adhkar", "b3ddf5866eb46155b60ade5fd9356d829a3848f42dbb92315084eae8ae9f5b17"),
        ("quran-pages", "68feca149095f2d4b68962a3f59e2a198acb47d0612968f178229f52cba0c297"),
        ("recitations", "3aebca4b2457fbd0dad351d93038347a7135d731aedc9e7e8daa2ca73b1e9ab3"),
        ("stations", "b9a4599f3fe8fd210c412df3967350426435a4b89a9052b9134b6f78c3d1582b"),
    ])
    func theContentChangesOnlyThroughTheGeneratorAndANewReview(name: String, sha256: String) throws {
        let digest = SHA256.hash(data: try bundledJSON(name))
        #expect(digest.map { String(format: "%02x", $0) }.joined() == sha256)
    }

    @Test func theTimingsChangeOnlyThroughTheGeneratorToo() throws {
        var hash = SHA256()
        for reciter in Recitations.reciters {
            hash.update(data: try bundledJSON(Recitations.timingFile(of: reciter.id)))
        }
        #expect(
            hash.finalize().map { String(format: "%02x", $0) }.joined()
                == "2afcb88c1663728050b2edeb25945cf9f9c2c1e35eca3462ae290c5f410e411e"
        )
    }
}
