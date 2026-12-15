//
//  SystemStatsManager.swift
//  boringNotch
//
//  Samples CPU and memory usage with public Mach APIs. Sampling only runs
//  while a view that shows the numbers is on screen, so the feature costs
//  nothing when the Stats tab is not open.
//

import Combine
import Darwin
import Defaults
import Foundation

@MainActor
final class SystemStatsManager: ObservableObject {
    static let shared = SystemStatsManager()

    /// nil until the first full interval has been measured.
    @Published private(set) var cpuUsage: Double?
    @Published private(set) var memory: MemoryUsage?

    private var subscriberCount = 0
    private var samplingTask: Task<Void, Never>?
    private var previousTicks: CPUTicks?
    private var enabledCancellable: AnyCancellable?

    private init() {
        enabledCancellable = Defaults.publisher(.systemStatsEnabled)
            .sink { [weak self] change in
                Task { @MainActor in
                    guard let self else { return }
                    if change.newValue { self.startIfNeeded() } else { self.stop() }
                }
            }
    }

    // MARK: - Subscription

    /// Call from `.onAppear` of a view that shows stats; balance with `endObserving()`.
    func beginObserving() {
        subscriberCount += 1
        startIfNeeded()
    }

    func endObserving() {
        subscriberCount = max(0, subscriberCount - 1)
        if subscriberCount == 0 { stop() }
    }

    private func startIfNeeded() {
        guard samplingTask == nil, subscriberCount > 0, Defaults[.systemStatsEnabled] else { return }
        // A baseline from an earlier session would average over the whole gap,
        // so take a fresh one now. The last CPU value stays on screen until the
        // first new reading replaces it.
        previousTicks = Self.readCPUTicks()
        if let memory = Self.readMemory() { self.memory = memory }

        samplingTask = Task { [weak self] in
            // CPU usage needs two readings, so take the first one quickly
            // instead of waiting a full refresh interval.
            try? await Task.sleep(for: .milliseconds(500))
            while !Task.isCancelled {
                guard let self else { return }
                self.sample()
                let interval = max(1.0, Defaults[.systemStatsRefreshInterval])
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    private func stop() {
        samplingTask?.cancel()
        samplingTask = nil
    }

    private func sample() {
        if let ticks = Self.readCPUTicks() {
            if let previous = previousTicks, let usage = CPUTicks.usage(from: previous, to: ticks) {
                cpuUsage = usage
            }
            previousTicks = ticks
        }
        if let memory = Self.readMemory() {
            self.memory = memory
        }
    }

    // MARK: - Readers

    nonisolated static func readCPUTicks() -> CPUTicks? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO,
                                         &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        var ticks = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        for cpu in 0..<Int(cpuCount) {
            let base = cpu * Int(CPU_STATE_MAX)
            ticks.user += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            ticks.system += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            ticks.idle += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            ticks.nice += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }
        return ticks
    }

    nonisolated static func readMemory() -> MemoryUsage? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)

        return MemoryUsage.from(
            internalPages: UInt64(stats.internal_page_count),
            purgeablePages: UInt64(stats.purgeable_count),
            wiredPages: UInt64(stats.wire_count),
            compressedPages: UInt64(stats.compressor_page_count),
            pageSize: UInt64(pageSize),
            total: ProcessInfo.processInfo.physicalMemory
        )
    }
}
