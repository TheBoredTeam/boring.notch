import Darwin
import Foundation
import UsageSnapshot

final class ProviderProcess {
    private static let admission = NSLock()
    private static var running = Set<String>()

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let deadline = DispatchTime.now().uptimeNanoseconds + 15_000_000_000
    private var pending = Data()
    private var buffer = [UInt8](repeating: 0, count: 4096)

    static func executable(named tool: String) -> String? {
        ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":").filter { $0.hasPrefix("/") }
            .lazy.map { String($0) + "/" + tool }.first(where: FileManager.default.isExecutableFile(atPath:))
    }

    init(_ tool: String, _ arguments: [String], directory: URL) throws {
        guard let command = Self.executable(named: tool) else { throw UsageReading.Issue.toolMissing }
        guard Self.admission.withLock({ Self.running.insert(tool).inserted }) else { throw UsageReading.Issue.unavailable }
        process.executableURL = URL(fileURLWithPath: command)
        process.arguments = arguments
        process.currentDirectoryURL = directory
        let safeKeys: Set<String> = ["HOME", "USER", "LOGNAME", "PATH", "TMPDIR", "LANG", "LC_ALL", "CODEX_HOME"]
        process.environment = ProcessInfo.processInfo.environment.filter { safeKeys.contains($0.key) }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in Self.release(tool) }
        do { try process.run() }
        catch { Self.release(tool); throw error }
    }

    private static func release(_ tool: String) {
        _ = admission.withLock { running.remove(tool) }
    }

    func send(_ message: [String: Any]) throws {
        var data = try JSONSerialization.data(withJSONObject: message)
        data.append(0x0A)
        try input.fileHandleForWriting.write(contentsOf: data)
    }

    func result(for id: Int) throws -> [String: Any] {
        while true {
            if let end = pending.firstIndex(of: 0x0A) {
                let line = Data(pending[..<end])
                pending.removeSubrange(...end)
                guard let reply = try JSONSerialization.jsonObject(with: line) as? [String: Any],
                      reply["id"] as? Int == id else { continue }
                guard let result = reply["result"] as? [String: Any] else { throw UsageReading.Issue.unavailable }
                return result
            }
            guard try appendOutput() else { throw UsageReading.Issue.unavailable }
        }
    }

    func collect() throws -> Data {
        try input.fileHandleForWriting.close()
        while try appendOutput() {}
        return pending
    }

    private func appendOutput() throws -> Bool {
        let now = DispatchTime.now().uptimeNanoseconds
        guard now < deadline else { throw UsageReading.Issue.unavailable }
        var fd = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN | POLLHUP), revents: 0)
        guard poll(&fd, 1, Int32((deadline - now) / 1_000_000 + 1)) > 0 else { throw UsageReading.Issue.unavailable }
        // A short JSON-RPC reply doesn't close the pipe. Read only what the kernel has ready.
        let count = buffer.withUnsafeMutableBytes { Darwin.read(fd.fd, $0.baseAddress, $0.count) }
        if count == 0 { return false }
        guard count > 0 else { throw UsageReading.Issue.unavailable }
        guard pending.count + count <= UsageFiles.maximumSize else { throw UsageReading.Issue.unsupported }
        pending.append(contentsOf: buffer.prefix(count))
        return true
    }

    func finish() {
        // EOF asks the tool to shut down. Don't kill it while it might be saving a renewed credential.
        try? input.fileHandleForWriting.close()
        try? output.fileHandleForReading.close()
    }
}
