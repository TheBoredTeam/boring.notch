//
//  WritingDirectionTests.swift
//  boringNotchTests
//

import SwiftUI
import XCTest

@testable import boringNotch

final class WritingDirectionTests: XCTestCase {
    func testFollowsTheFirstLetter() {
        let cases: [(String, LayoutDirection)] = [
            ("أغنية", .rightToLeft),
            ("שלום", .rightToLeft),
            ("Hello", .leftToRight),
            ("日本語", .leftToRight),
            ("123 - أغنية", .rightToLeft),
            ("🎵 Hello", .leftToRight),
            ("أغنية - Artist", .rightToLeft),
            ("Artist - أغنية", .leftToRight),
        ]
        for (text, direction) in cases {
            XCTAssertEqual(text.writingDirection, direction, text)
        }
    }

    func testIsUnknownWithoutALetter() {
        for text in ["", "   ", "123 - 456", "🎵!"] {
            XCTAssertNil(text.writingDirection, text)
        }
    }
}
