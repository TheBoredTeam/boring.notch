//
//  SystemStatsManager.swift
//  boringNotch
//
//  Samples CPU and memory usage with public Mach APIs. Sampling only runs
//  while the notch is open, so the feature costs nothing while it is closed.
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

    /// How often to refresh while the notch is open.
    static let sampleInterval: Duration = .milliseconds(500)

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

    /// Call when the notch opens; balance with `endObserving()` when it closes.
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
        if let memory = Self.readMemory(), self.memory == nil { self.memory = memory }

        samplingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.sampleInterval)
                guard let self, !Task.isCancelled else { return }
                self.sample()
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
                // Publishing redraws and animates the gauges, so only publish
                // when the whole-percent value on screen would change.
                let shown = (usage * 100).rounded() / 100
                if shown != cpuUsage { cpuUsage = shown }
            }
            previousTicks = ticks
        }
        if let memory = Self.readMemory() {
            // Same for memory: ignore changes smaller than 0.1 GB.
            let step: UInt64 = 100_000_000
            let shown = MemoryUsage(used: (memory.used + step / 2) / step * step, total: memory.total)
            if shown != self.memory { self.memory = shown }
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
