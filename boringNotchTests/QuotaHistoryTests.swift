// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import XCTest
@testable import boringNotch

@MainActor
final class QuotaHistoryTests: XCTestCase {
    func testRecordsOnlyRealUniqueSamplesAndClearsWithoutRestoringOldReadings() async throws {
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let actual = temporary.appendingPathComponent("actual", isDirectory: true)
        try FileManager.default.createDirectory(at: actual, withIntermediateDirectories: true)
        let alias = temporary.appendingPathComponent("alias", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: actual)
        let url = alias.appendingPathComponent("History.sqlite")
        let store = QuotaHistoryStore(url: url)
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let old = now.addingTimeInterval(-QuotaHistoryStore.retention - 60)
        let cap = UsageLimit(id: "limit", title: "Monthly allowance", unit: .percent, remaining: 22)
        let unlimited = UsageLimit(id: "unlimited", title: "Chat", unit: .unlimited)
        let balance = UsageLimit(id: "USD", title: "USD API balance", unit: .currency, remaining: 18.50, currencyCode: "USD")
        let expired = try await store.record([.init(provider: .copilot, checkedAt: old, limits: [cap])], now: old)
        XCTAssertTrue(expired)
        let copilot = UsageReading(provider: .copilot, checkedAt: now, limits: [cap, unlimited])
        let deepSeek = UsageReading(provider: .deepSeek, checkedAt: now, limits: [balance])
        let saved = try await store.record([copilot, deepSeek], now: now)
        let duplicate = try await store.record([copilot, deepSeek], now: now)
        XCTAssertTrue(saved)
        XCTAssertFalse(duplicate)
        let list = try await store.series(for: .copilot, since: old, now: now)
        XCTAssertEqual(list.map(\.title), ["Monthly allowance"])
        let entry = try XCTUnwrap(list.first)
        let points = try await store.points(for: .copilot, series: entry.id, since: old)
        XCTAssertEqual(points.map(\.observedAt), [now])
        XCTAssertEqual(points.map(\.value), [0.22])
        let restarted = QuotaHistoryStore(url: url)
        let balanceSeries = try await restarted.series(for: .deepSeek, since: old, now: now)
        let balanceEntry = try XCTUnwrap(balanceSeries.first)
        XCTAssertEqual(balanceEntry.id.scale, "USD")
        let balances = try await restarted.points(for: .deepSeek, series: balanceEntry.id, since: old)
        XCTAssertEqual(balances.map(\.value), [18.50])
        try await store.clear(now: now.addingTimeInterval(1))
        let reopenedAfterClear = QuotaHistoryStore(url: url)
        let replay = try await reopenedAfterClear.record([copilot], now: now.addingTimeInterval(2))
        XCTAssertFalse(replay)
        let remaining = try await reopenedAfterClear.series(for: .copilot, since: old, now: now.addingTimeInterval(2))
        XCTAssertTrue(remaining.isEmpty)
        let newCheck = UsageReading(provider: .copilot, checkedAt: now.addingTimeInterval(2), limits: [cap])
        let accepted = try await reopenedAfterClear.record([newCheck], now: newCheck.checkedAt)
        XCTAssertTrue(accepted)
    }

    func testTraceDoesNotJoinAcrossResetOrUnobservedGaps() {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let reset = start.addingTimeInterval(90)
        let points = [
            QuotaHistoryPoint(observedAt: start, value: 0.28, resetsAt: reset),
            .init(observedAt: start.addingTimeInterval(60), value: 0.12, resetsAt: reset),
            .init(observedAt: start.addingTimeInterval(120), value: 1, resetsAt: nil),
            .init(observedAt: start.addingTimeInterval(240), value: 0.78, resetsAt: nil),
            .init(observedAt: start.addingTimeInterval(361), value: 0.65, resetsAt: nil)
        ]
        let trace = QuotaTrace(points: points)
        XCTAssertEqual(trace.resets, [reset])
        XCTAssertEqual(trace.segments, [Array(points[0...1]), Array(points[2...3]), [points[4]]])
        XCTAssertEqual(trace.nearest(to: start.addingTimeInterval(238)), points[3])
    }

    func testTraceFitsRecordedSpanAndKeepsIntermediateChecks() {
        let start = Date(timeIntervalSince1970: 1_798_000_000)
        let points = [
            QuotaHistoryPoint(observedAt: start, value: 0.82, resetsAt: nil),
            .init(observedAt: start.addingTimeInterval(330), value: 0.8, resetsAt: nil),
            .init(observedAt: start.addingTimeInterval(390), value: 0.71, resetsAt: nil),
            .init(observedAt: start.addingTimeInterval(450), value: 0.68, resetsAt: nil)
        ]
        XCTAssertNil(QuotaTrace(points: []).plotRange)
        XCTAssertNil(QuotaTrace(points: [points[0]]).plotRange)
        let trace = QuotaTrace(points: points)
        XCTAssertEqual(trace.plotRange, start...points[3].observedAt)
        XCTAssertEqual(trace.segments, [[points[0]], Array(points[1...])])
        XCTAssertEqual(trace.nearest(to: start.addingTimeInterval(385)), points[2])
    }
}
