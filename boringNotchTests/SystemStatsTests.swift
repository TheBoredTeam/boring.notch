//
//  SystemStatsTests.swift
//  boringNotch
//
//  Covers the CPU delta and memory arithmetic behind the Stats tab, plus a
//  smoke test that the Mach readers return sane values on this machine.
//

import XCTest
@testable import boringNotch

final class SystemStatsTests: XCTestCase {

    func testCPUUsageIsBusyShareOfElapsedTicks() {
        let previous = CPUTicks(user: 100, system: 50, idle: 850, nice: 0)
        let current = CPUTicks(user: 200, system: 100, idle: 1_000, nice: 0)
        // busy +150, total +300
        XCTAssertEqual(CPUTicks.usage(from: previous, to: current)!, 0.5, accuracy: 1e-9)
    }

    func testCPUUsageRejectsCountersThatDidNotAdvance() {
        let ticks = CPUTicks(user: 10, system: 10, idle: 10, nice: 0)
        XCTAssertNil(CPUTicks.usage(from: ticks, to: ticks))
    }

    func testCPUUsageRejectsCountersThatWentBackwards() {
        let previous = CPUTicks(user: 500, system: 500, idle: 500, nice: 0)
        let current = CPUTicks(user: 100, system: 100, idle: 2_000, nice: 0)
        XCTAssertNil(CPUTicks.usage(from: previous, to: current))
    }

    func testMemoryUsedExcludesPurgeableAndClampsToTotal() {
        let memory = MemoryUsage.from(internalPages: 100, purgeablePages: 20, wiredPages: 30,
                                      compressedPages: 10, pageSize: 4_096, total: 1_000_000)
        XCTAssertEqual(memory.used, 120 * 4_096)

        let overfull = MemoryUsage.from(internalPages: 1_000, purgeablePages: 0, wiredPages: 0,
                                        compressedPages: 0, pageSize: 4_096, total: 1_000)
        XCTAssertEqual(overfull.fraction, 1)
    }

    func testReadersReturnPlausibleValues() throws {
        let ticks = try XCTUnwrap(SystemStatsManager.readCPUTicks())
        XCTAssertGreaterThan(ticks.total, 0)

        let memory = try XCTUnwrap(SystemStatsManager.readMemory())
        XCTAssertEqual(memory.total, ProcessInfo.processInfo.physicalMemory)
        XCTAssertGreaterThan(memory.used, 0)
    }
}
