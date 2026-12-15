//
//  SystemStatsModels.swift
//  boringNotch
//
//  Plain value types behind the Stats tab. Kept free of system calls so the
//  arithmetic can be unit tested.
//

import Foundation

/// Cumulative CPU tick counters summed over all cores.
struct CPUTicks: Equatable {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    var busy: UInt64 { user + system + nice }
    var total: UInt64 { busy + idle }

    /// CPU usage between two readings, from 0 to 1. Returns nil when the
    /// counters went backwards or did not move (e.g. a core went offline).
    static func usage(from previous: CPUTicks, to current: CPUTicks) -> Double? {
        guard current.total > previous.total, current.busy >= previous.busy else { return nil }
        let busy = Double(current.busy - previous.busy)
        let total = Double(current.total - previous.total)
        return min(1, max(0, busy / total))
    }
}

/// Memory reading in bytes.
struct MemoryUsage: Equatable {
    var used: UInt64
    var total: UInt64

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(used) / Double(total))
    }

    /// Matches Activity Monitor's "Memory Used": app memory (internal minus
    /// purgeable) plus wired plus compressed.
    static func from(internalPages: UInt64, purgeablePages: UInt64, wiredPages: UInt64,
                     compressedPages: UInt64, pageSize: UInt64, total: UInt64) -> MemoryUsage {
        let appPages = internalPages > purgeablePages ? internalPages - purgeablePages : 0
        let used = (appPages + wiredPages + compressedPages) * pageSize
        return MemoryUsage(used: min(used, total), total: total)
    }
}
