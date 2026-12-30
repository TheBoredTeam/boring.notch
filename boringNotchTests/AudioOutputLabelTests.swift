//
//  AudioOutputLabelTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

final class AudioOutputLabelTests: XCTestCase {
    func testBuiltInSpeakersUseShortLabel() {
        XCTAssertEqual(
            AudioOutputRouteResolver.outputLabel(deviceName: "MacBook Air Speakers", kind: .builtInSpeaker),
            NSLocalizedString("Speakers", comment: "")
        )
    }

    func testOtherDevicesKeepTheirName() {
        XCTAssertEqual(
            AudioOutputRouteResolver.outputLabel(deviceName: "AirPods Pro", kind: .airPodsPro),
            "AirPods Pro"
        )
    }

    func testMissingNameHasNoLabel() {
        XCTAssertNil(AudioOutputRouteResolver.outputLabel(deviceName: "", kind: .unknown))
    }
}
