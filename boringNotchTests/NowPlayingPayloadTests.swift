//
//  NowPlayingPayloadTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

final class NowPlayingPayloadTests: XCTestCase {

    private func decode(_ json: String) throws -> NowPlayingPayload {
        try JSONDecoder().decode(NowPlayingPayload.self, from: Data(json.utf8))
    }

    func testMicrosecondKeysKeepFractions() throws {
        let payload = try decode(
            #"{"durationMicros":180500000,"elapsedTimeMicros":1250000,"timestampEpochMicros":1700000000750000}"#
        )

        XCTAssertEqual(payload.durationInSeconds, 180.5)
        XCTAssertEqual(payload.elapsedTimeInSeconds, 1.25)
        XCTAssertEqual(payload.timestampDate, Date(timeIntervalSince1970: 1_700_000_000.75))
    }

    func testSecondKeysStillDecodeAndAbsentKeysStayNil() throws {
        let payload = try decode(#"{"elapsedTime":2,"timestamp":"2023-11-14T22:13:20Z"}"#)

        XCTAssertNil(payload.durationInSeconds)
        XCTAssertEqual(payload.elapsedTimeInSeconds, 2)
        XCTAssertEqual(payload.timestampDate, Date(timeIntervalSince1970: 1_700_000_000))
    }
}
