//
//  ExternalDisplayDDC.swift
//  Hardware brightness for external displays (DDC/CI) on Apple Silicon.
//
//  Runs in the non-sandboxed XPC helper: the sandboxed app cannot open the display service.
//

import CoreGraphics
import Foundation
import IOKit

@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> Unmanaged<CFTypeRef>?
@_silgen_name("IOAVServiceCopyEDID")
private func IOAVServiceCopyEDID(_ service: CFTypeRef, _ edid: UnsafeMutablePointer<Unmanaged<CFData>?>) -> IOReturn
@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ service: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn
@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ service: CFTypeRef, _ chip: UInt32, _ offset: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> IOReturn

struct DisplayIdentity: Hashable {
    let vendor: UInt32
    let product: UInt32
    let serial: UInt32
}

/// One external display's DDC/CI channel. Not thread-safe: use from a single serial queue.
final class DDCChannel {
    private static let chip: UInt32 = 0x37
    private static let host: UInt32 = 0x51
    private static let luminance: UInt8 = 0x10
    private static let settle: UInt32 = 50_000

    let identity: DisplayIdentity?
    private let service: CFTypeRef
    private var maximum: UInt16?

    init(service: CFTypeRef) {
        self.service = service
        var edid: Unmanaged<CFData>?
        if IOAVServiceCopyEDID(service, &edid) == kIOReturnSuccess, let data = edid?.takeRetainedValue() {
            identity = Self.parse(edid: [UInt8](data as Data))
        } else {
            identity = nil
        }
    }

    static func parse(edid b: [UInt8]) -> DisplayIdentity? {
        guard b.count >= 16, b[0] == 0, b[1] == 0xFF else { return nil }
        return DisplayIdentity(
            vendor: UInt32(b[8]) << 8 | UInt32(b[9]),
            product: UInt32(b[11]) << 8 | UInt32(b[10]),
            serial: UInt32(b[15]) << 24 | UInt32(b[14]) << 16 | UInt32(b[13]) << 8 | UInt32(b[12])
        )
    }

    /// Brightness as 0...1, or nil when the display does not answer.
    func brightness() -> Float? {
        guard let reply = readLuminance() else { return nil }
        maximum = reply.max
        return min(Float(reply.current) / Float(reply.max), 1)
    }

    @discardableResult
    func setBrightness(_ value: Float) -> Bool {
        guard value.isFinite else { return false }
        if maximum == nil { _ = brightness() }
        guard let maximum else { return false }
        let raw = UInt16((min(max(value, 0), 1) * Float(maximum)).rounded())
        return write([0x84, 0x03, Self.luminance, UInt8(raw >> 8), UInt8(raw & 0xFF)])
    }

    private func readLuminance() -> (current: UInt16, max: UInt16)? {
        for _ in 0..<4 {
            guard write([0x82, 0x01, Self.luminance]) else { continue }
            var reply = [UInt8](repeating: 0, count: 11)
            let status = IOAVServiceReadI2C(service, Self.chip, Self.host, &reply, UInt32(reply.count))
            usleep(Self.settle)
            if status == kIOReturnSuccess, let parsed = Self.parse(reply: reply) { return parsed }
        }
        return nil
    }

    static func parse(reply r: [UInt8]) -> (current: UInt16, max: UInt16)? {
        guard r.count >= 11, r[2] == 0x02, r[3] == 0x00, r[4] == luminance,
              r[0..<10].reduce(0x50, ^) == r[10] else { return nil }
        let max = UInt16(r[6]) << 8 | UInt16(r[7])
        let current = UInt16(r[8]) << 8 | UInt16(r[9])
        return max > 0 ? (current, max) : nil
    }

    private func write(_ payload: [UInt8]) -> Bool {
        var packet = payload
        packet.append(payload.reduce(0x6E ^ UInt8(Self.host), ^))
        let status = IOAVServiceWriteI2C(service, Self.chip, Self.host, &packet, UInt32(packet.count))
        usleep(Self.settle)
        return status == kIOReturnSuccess
    }
}

enum ExternalDisplays {
    /// Pairs each online external display with its DDC channel, by EDID identity.
    static func channels() -> [CGDirectDisplayID: DDCChannel] {
        var available = services().map(DDCChannel.init)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)

        var result: [CGDirectDisplayID: DDCChannel] = [:]
        for id in ids.prefix(Int(count)) where CGDisplayIsBuiltin(id) == 0 {
            let wanted = DisplayIdentity(vendor: CGDisplayVendorNumber(id), product: CGDisplayModelNumber(id), serial: CGDisplaySerialNumber(id))
            let index = available.firstIndex { $0.identity == wanted }
                ?? available.firstIndex { $0.identity?.vendor == wanted.vendor && $0.identity?.product == wanted.product }
            if let index { result[id] = available.remove(at: index) }
        }
        return result
    }

    private static func services() -> [CFTypeRef] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == kIOReturnSuccess else { return [] }
        defer { IOObjectRelease(iterator) }
        var found: [CFTypeRef] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard location == "External", let service = IOAVServiceCreateWithService(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
            found.append(service)
        }
        return found
    }
}

/// Serialises all DDC traffic and keeps channels open between calls.
final class ExternalDisplayBrightness {
    static let shared = ExternalDisplayBrightness()

    private let queue = DispatchQueue(label: "theboringteam.boringnotch.ddc", qos: .userInitiated)
    private var channels: [CGDirectDisplayID: DDCChannel] = [:]

    func read(_ id: CGDirectDisplayID, reply: @escaping (Float?) -> Void) {
        queue.async { reply(self.perform(on: id) { $0.brightness() }) }
    }

    func write(_ value: Float, to id: CGDirectDisplayID, reply: @escaping (Bool) -> Void) {
        queue.async { reply(self.perform(on: id) { $0.setBrightness(value) ? true : nil } ?? false) }
    }

    /// Reconnecting a display leaves its old channel dead, so reopen the channels once before giving up.
    private func perform<T>(on id: CGDirectDisplayID, _ body: (DDCChannel) -> T?) -> T? {
        if let channel = channels[id], let result = body(channel) { return result }
        channels = ExternalDisplays.channels()
        return channels[id].flatMap(body)
    }
}
