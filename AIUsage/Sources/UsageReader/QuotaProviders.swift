import Foundation
import SwiftProtobuf
import UsageSnapshot

func resetTime(_ seconds: Int64?) -> Date? {
    guard let seconds, seconds > 0 else { return nil }
    return Date(timeIntervalSince1970: Double(seconds))
}

func percent(_ value: Double?) -> Double? {
    guard let value, value.isFinite, (0...100).contains(value) else { return nil }
    return value
}

enum CodexQuota {
    private struct Response: Decodable {
        let rateLimits: Bucket?
        let rateLimitsByLimitId: [String: Bucket]?
    }

    private struct Bucket: Decodable {
        let limitName: String?
        let primary: Window?
        let secondary: Window?
        let individualLimit: Spend?
    }

    private struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let resetsAt: Int64?
    }

    private struct Spend: Decodable {
        let limit: String
        let used: String
        let resetsAt: Int64?
    }

    static func read(in directory: URL, includeTokens: Bool) throws -> (UsageReading, [CodexTokenDay]?) {
        let client = try ProviderProcess("codex", ["app-server", "--listen", "stdio://"], directory: directory)
        defer { client.finish() }
        try client.send(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "boring_notch_usage", "version": "1.0.0"]]])
        _ = try client.result(for: 1)
        try client.send(["method": "initialized"])
        try client.send(["id": 2, "method": "account/read", "params": ["refreshToken": false]])
        let account = try client.result(for: 2)["account"] as? [String: Any]
        guard account?["type"] as? String == "chatgpt" else { throw UsageReading.Issue.signIn }
        let reading: UsageReading
        do {
            try client.send(["id": 3, "method": "account/rateLimits/read"])
            let data = try JSONSerialization.data(withJSONObject: client.result(for: 3))
            reading = UsageReading(provider: .codex, limits: try decode(data))
        } catch {
            reading = UsageReading(provider: .codex, issue: error as? UsageReading.Issue ?? .unavailable)
        }
        guard includeTokens else { return (reading, nil) }
        do {
            try client.send(["id": 4, "method": "account/usage/read"])
            let data = try JSONSerialization.data(withJSONObject: client.result(for: 4))
            return (reading, try decodeTokenDays(data))
        } catch {
            return (reading, [])
        }
    }

    static func decodeTokenDays(_ data: Data, now: Date = .now) throws -> [CodexTokenDay] {
        struct Response: Decodable {
            struct Bucket: Decodable {
                let startDate: String
                let tokens: Int
            }

            let dailyUsageBuckets: [Bucket]?
        }
        guard let buckets = try JSONDecoder().decode(Response.self, from: data).dailyUsageBuckets else { return [] }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .gmt
        formatter.dateFormat = "yyyy-MM-dd"
        var byDay: [Date: Int] = [:]
        for bucket in buckets {
            guard bucket.tokens >= 0, let day = formatter.date(from: bucket.startDate),
                  day <= now, formatter.string(from: day) == bucket.startDate else { continue }
            byDay[day] = bucket.tokens
        }
        return byDay.sorted { $0.key < $1.key }.suffix(90).map { CodexTokenDay(day: $0.key, tokens: $0.value) }
    }

    static func decode(_ data: Data) throws -> [UsageLimit] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let meters = response.rateLimitsByLimitId ?? [:]
        let buckets = meters.isEmpty ? (response.rateLimits.map { ["codex": $0] } ?? [:]) : meters
        var result: [UsageLimit] = []
        for id in buckets.keys.sorted(by: { ($0 == "codex" ? 0 : 1, $0) < ($1 == "codex" ? 0 : 1, $1) }) {
            guard let bucket = buckets[id] else { continue }
            let name = id == "codex" ? "" : String((bucket.limitName ?? id).prefix(40)) + " · "
            if let spend = bucket.individualLimit,
               let ceiling = Double(spend.limit), let used = Double(spend.used),
               ceiling.isFinite, used.isFinite, ceiling > 0, used >= 0 {
                result.append(UsageLimit(id: "\(id):spend", title: name + "Spend cap", unit: .credits,
                                         remaining: max(0, ceiling - used), limit: ceiling, resetsAt: resetTime(spend.resetsAt)))
            }
            for (role, window) in [("Primary", bucket.primary), ("Secondary", bucket.secondary)] {
                guard let window, let used = percent(window.usedPercent) else { continue }
                let label = window.windowDurationMins.flatMap { minutes -> String? in
                    guard minutes > 0 else { return nil }
                    if minutes.isMultiple(of: 1440) { return "\(minutes / 1440)d window" }
                    if minutes.isMultiple(of: 60) { return "\(minutes / 60)h window" }
                    return "\(minutes)m window"
                } ?? "\(role) window"
                result.append(UsageLimit(id: "\(id):\(role)", title: name + label, unit: .percent,
                                         remaining: 100 - used, resetsAt: resetTime(window.resetsAt)))
            }
        }
        guard !result.isEmpty else { throw UsageReading.Issue.unsupported }
        return result
    }
}

enum CopilotQuota {
    private struct Response: Decodable {
        let issue: UsageReading.Issue?
        let quotas: [String: Bucket]?
    }

    private struct Bucket: Decodable {
        let isUnlimitedEntitlement: Bool?
        let entitlementRequests: Double?
        let remainingPercentage: Double?
        let resetDate: String?
    }

    static func read(in directory: URL) throws -> [UsageLimit] {
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = package.appendingPathComponent("Tools/copilot-quota.mjs")
        let sdk = package.appendingPathComponent("Tools/node_modules/@microsoft/copilot-sdk/package.json")
        guard FileManager.default.fileExists(atPath: sdk.path) else { throw UsageReading.Issue.toolMissing }
        guard let cli = ProviderProcess.executable(named: "copilot") else { throw UsageReading.Issue.toolMissing }
        let task = try ProviderProcess("node", [script.path, cli], directory: directory)
        defer { task.finish() }
        return try decode(JSONSerialization.data(withJSONObject: task.result(for: 1)))
    }

    static func decode(_ data: Data) throws -> [UsageLimit] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        if let issue = response.issue { throw issue }
        let formatter = ISO8601DateFormatter()
        let quotas = [("premium_interactions", "Monthly allowance"), ("chat", "Chat"), ("completions", "Completions")].compactMap { id, title -> UsageLimit? in
            guard let bucket = response.quotas?[id] else { return nil }
            let resetsAt = bucket.resetDate.flatMap { value in
                formatter.date(from: value.count == 10 ? value + "T00:00:00Z" : value)
            }
            if bucket.isUnlimitedEntitlement == true || bucket.entitlementRequests == -1 {
                return UsageLimit(id: id, title: title, unit: .unlimited, resetsAt: resetsAt)
            }
            guard let remaining = percent(bucket.remainingPercentage) else { return nil }
            return UsageLimit(id: id, title: title, unit: .percent, remaining: remaining, resetsAt: resetsAt)
        }
        guard !quotas.isEmpty else { throw UsageReading.Issue.unsupported }
        return quotas
    }
}

enum QuotaHTTP {
    private final class RefuseRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func readBearer(_ endpoint: String, key name: String) async throws -> Data {
        guard let key = ProcessInfo.processInfo.environment[name], !key.isEmpty else { throw UsageReading.Issue.notConfigured }
        guard key.utf8.count <= 8192, key.utf8.allSatisfy({ (33...126).contains($0) }),
              let url = URL(string: endpoint) else { throw UsageReading.Issue.rejected }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await fetch(request, limit: UsageFiles.maximumSize)
    }

    static func fetch(_ request: URLRequest, limit: Int) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 12
        let session = URLSession(configuration: config, delegate: RefuseRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 401, 403: throw UsageReading.Issue.rejected
        default: throw UsageReading.Issue.unavailable
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw UsageReading.Issue.unsupported }
            data.append(byte)
        }
        return data
    }
}

enum DevinQuota {
    static func credential(in data: Data) throws -> String {
        guard let text = String(data: data, encoding: .utf8) else { throw UsageReading.Issue.rejected }
        let values = text.split(whereSeparator: \.isNewline).compactMap { line -> Substring? in
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == "windsurf_api_key" else { return nil }
            return parts[1]
        }
        guard values.count == 1,
              let value = try JSONSerialization.jsonObject(with: Data(values[0].utf8), options: .fragmentsAllowed) as? String,
              !value.isEmpty, value.utf8.count <= 8192,
              value.utf8.allSatisfy({ (33...126).contains($0) }) else { throw UsageReading.Issue.rejected }
        return value
    }

    static func read(credentialAt file: URL, in directory: URL) async throws -> [UsageLimit] {
        guard file.lastPathComponent == "credentials.toml", file.deletingLastPathComponent().lastPathComponent == "devin",
              file.standardizedFileURL.path == file.resolvingSymlinksInPath().path else { throw UsageReading.Issue.rejected }
        let token: String
        do { token = try credential(in: UsageFiles.privateData(at: file, limit: 64 * 1024)) }
        catch let error as POSIXError where error.code != .ENOENT { throw UsageReading.Issue.unavailable }
        catch { throw UsageReading.Issue.signIn }
        let installed = try ProviderProcess("devin", ["--version"], directory: directory)
        defer { installed.finish() }
        let versionOutput = String(decoding: try installed.collect(), as: UTF8.self)
        guard let versionRange = versionOutput.range(of: #"[0-9]+\.[0-9]+\.[0-9]+"#, options: .regularExpression) else {
            throw UsageReading.Issue.unsupported
        }
        let version = String(versionOutput[versionRange])
        var input = Notch_Devin_StatusRequest()
        input.metadata.apiKey = token.split(separator: ".").count == 3 && !token.hasPrefix("devin-session-token$")
            ? "devin-session-token$" + token : token
        input.metadata.ideName = "devin-cli"
        input.metadata.ideType = "chisel"
        input.metadata.ideVersion = version
        input.metadata.extensionName = "chisel"
        input.metadata.extensionVersion = version
        input.metadata.os = "darwin"
        input.metadata.locale = "en"

        let url = URL(string: "https://server.codeium.com/exa.seat_management_pb.SeatManagementService/GetUserStatus")!
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/proto", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.httpBody = try input.serializedData()
        return try decode(await QuotaHTTP.fetch(request, limit: Self.responseLimit))
    }

    // The vendor status message also carries model configuration; it is larger than a local quota snapshot.
    private static let responseLimit = 2 * 1024 * 1024

    static func decode(_ data: Data) throws -> [UsageLimit] {
        var options = BinaryDecodingOptions()
        options.discardUnknownFields = true
        let response = try Notch_Devin_StatusResponse(serializedBytes: data, options: options)
        guard response.hasUserStatus, response.userStatus.hasPlanStatus else { throw UsageReading.Issue.unsupported }
        let status = response.userStatus.planStatus
        let plan = response.hasPlanInfo ? response.planInfo : status.planInfo
        var quotas: [UsageLimit] = []
        for (id, name, hidden, remaining, reset) in [
            ("daily", "Daily quota", plan.hideDailyQuota, status.dailyRemainingPercent, status.dailyResetAtUnix),
            ("weekly", "Weekly quota", plan.hideWeeklyQuota, status.weeklyRemainingPercent, status.weeklyResetAtUnix),
        ] {
            // Proto3 omits exhausted (zero) quotas; the reset or billing strategy establishes applicability.
            guard !hidden, reset > 0 || plan.billingStrategy == .quota, (0...100).contains(remaining) else { continue }
            quotas.append(UsageLimit(id: id, title: name, unit: .percent, remaining: Double(remaining), resetsAt: resetTime(reset)))
        }
        for (id, title, value, used, allowance) in [
            ("prompt", "Prompt credits", status.availablePromptCredits, status.usedPromptCredits, plan.monthlyPromptCredits),
            ("flow", "Flow credits", status.availableFlowCredits, status.usedFlowCredits, plan.monthlyFlowCredits),
            ("flex", "Flex credits", status.availableFlexCredits, status.usedFlexCredits, plan.monthlyFlexCreditPurchaseAmount),
        ] where value >= 0 && (value > 0 || used > 0 || allowance > 0) {
            quotas.append(UsageLimit(id: id, title: title, unit: .credits, remaining: Double(value),
                                     limit: allowance > 0 ? Double(allowance) : nil))
        }
        if status.hasOverageBalanceMicros, status.overageBalanceMicros >= 0 {
            quotas.append(UsageLimit(id: "overage", title: "On-demand balance", unit: .dollars,
                                     remaining: Double(status.overageBalanceMicros) / 1_000_000))
        }
        guard !quotas.isEmpty else { throw UsageReading.Issue.unsupported }
        return quotas
    }
}
