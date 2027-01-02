//
//  InlineOSDLabelTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

@MainActor
final class InlineOSDLabelTests: XCTestCase {
    func testVolumeShowsOutputLabel() {
        XCTAssertEqual(InlineOSD.label(for: .volume, outputLabel: "AirPods Pro", volumeSource: .builtin), "AirPods Pro")
    }

    func testVolumeFallsBackWithoutOutputLabel() {
        XCTAssertEqual(
            InlineOSD.label(for: .volume, outputLabel: nil, volumeSource: .builtin),
            NSLocalizedString("Volume", comment: "")
        )
    }

    func testBrightnessIgnoresOutputLabel() {
        XCTAssertEqual(
            InlineOSD.label(for: .brightness, outputLabel: "AirPods Pro", volumeSource: .builtin),
            NSLocalizedString("Brightness", comment: "")
        )
    }

    func testExternalVolumeSourceKeepsGenericLabel() {
        XCTAssertEqual(
            InlineOSD.label(for: .volume, outputLabel: "AirPods Pro", volumeSource: .betterDisplay),
            NSLocalizedString("Volume", comment: "")
        )
    }
}
