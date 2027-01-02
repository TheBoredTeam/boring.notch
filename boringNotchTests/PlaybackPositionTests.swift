//
//  PlaybackPositionTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

final class PlaybackPositionTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func apply(
        _ json: String,
        isDiff: Bool = true,
        to previous: PlaybackState,
        after seconds: TimeInterval
    ) throws -> PlaybackState {
        let payload = try JSONDecoder().decode(NowPlayingPayload.self, from: Data(json.utf8))
        var state = previous
        state.updatePosition(
            from: payload,
            isDiff: isDiff,
            previous: previous,
            receivedAt: start.addingTimeInterval(seconds)
        )
        state.isPlaying = payload.playing ?? previous.isPlaying
        state.playbackRate = payload.playbackRate ?? previous.playbackRate
        return state
    }

    private func timestamp(after seconds: TimeInterval) -> String {
        ISO8601DateFormatter().string(from: start.addingTimeInterval(seconds))
    }

    private func playingState() throws -> PlaybackState {
        try apply(
            #"{"elapsedTime": 0, "playbackRate": 1, "playing": true}"#,
            isDiff: false,
            to: PlaybackState(bundleIdentifier: "test"),
            after: 0
        )
    }

    func testRapidTogglesDoNotAccumulateTime() throws {
        var state = try playingState()

        for step in 1...100 {
            state = try apply(#"{"playing": \#(step.isMultiple(of: 2))}"#, to: state, after: Double(step) * 0.01)
        }

        // Playing for half of the first second.
        XCTAssertEqual(state.position(at: start.addingTimeInterval(1)), 0.5, accuracy: 0.001)
    }

    func testPausedIntervalIsNotCounted() throws {
        var state = try playingState()
        state = try apply(#"{"playing": false}"#, to: state, after: 4)
        XCTAssertEqual(state.position(at: start.addingTimeInterval(60)), 4, accuracy: 0.001)

        state = try apply(#"{"playing": true}"#, to: state, after: 60)
        XCTAssertEqual(state.position(at: start.addingTimeInterval(62)), 6, accuracy: 0.001)
    }

    func testTimestampOnlyDiffUsesLastReportedElapsedTime() throws {
        var state = try playingState()
        state = try apply(#"{"playing": false}"#, to: state, after: 3)
        state = try apply(#"{"playing": true}"#, to: state, after: 4)
        state = try apply(#"{"timestamp": "\#(timestamp(after: 5))"}"#, to: state, after: 5.4)

        XCTAssertEqual(state.position(at: start.addingTimeInterval(7.4)), 2, accuracy: 0.001)
    }

    func testOldTimestampIsKept() throws {
        let state = try apply(
            #"{"elapsedTime": 10, "timestamp": "\#(timestamp(after: 0))", "playing": true}"#,
            isDiff: false,
            to: PlaybackState(bundleIdentifier: "test"),
            after: 30
        )

        XCTAssertEqual(state.position(at: start.addingTimeInterval(30)), 40, accuracy: 0.001)
    }

    func testUnrelatedDiffKeepsPosition() throws {
        let previous = try playingState()
        let state = try apply(#"{"title": "New title"}"#, to: previous, after: 5)

        XCTAssertEqual(state.currentTime, previous.currentTime)
        XCTAssertEqual(state.lastUpdated, previous.lastUpdated)
    }
}
