import Foundation
import UsageSnapshot

enum ClaudeQuota {
    private struct AuthStatus: Decodable {
        let loggedIn: Bool
        let authMethod: String?
    }

    private struct StatusLine: Decodable {
        let rateLimits: Windows?

        enum CodingKeys: String, CodingKey { case rateLimits = "rate_limits" }
    }

    private struct Windows: Decodable {
        let fiveHour: Window?
        let sevenDay: Window?
        let spendLimit: Window?

        enum CodingKeys: String, CodingKey {
            case fiveHour = "five_hour", sevenDay = "seven_day", spendLimit = "spend_limit"
        }
    }

    private struct Window: Decodable {
        let usedPercentage: Double?
        let resetsAt: Int64?
        let usedUSD: Double?
        let limitUSD: Double?

        enum CodingKeys: String, CodingKey {
            case usedPercentage = "used_percentage", resetsAt = "resets_at", usedUSD = "used_usd", limitUSD = "limit_usd"
        }
    }

    static func checkSignIn(in directory: URL) throws -> [UsageLimit] {
        let task = try ProviderProcess("claude", ["auth", "status"], directory: directory)
        defer { task.finish() }
        let status = try JSONDecoder().decode(AuthStatus.self, from: task.collect())
        guard status.loggedIn else { throw UsageReading.Issue.signIn }
        throw status.authMethod == "claude.ai" ? UsageReading.Issue.awaitingData : UsageReading.Issue.awaitingGatewayData
    }

    static func decode(_ data: Data, at time: Date = .now) throws -> UsageReading? {
        let source = try JSONDecoder().decode(StatusLine.self, from: data)
        guard let windows = source.rateLimits else { return nil }
        var limits: [UsageLimit] = []
        for (id, title, candidate) in [("5h", "5h window", windows.fiveHour), ("7d", "7d window", windows.sevenDay),
                                       ("spend", "Gateway spend cap", windows.spendLimit)] {
            guard let window = candidate else { continue }
            let reset = resetTime(window.resetsAt)
            if let reset, reset <= time { continue }
            // Gateway percentages arrive with each response; the dollar estimate may be older.
            if let used = window.usedPercentage, used.isFinite, used >= 0, id == "spend" || used <= 100 {
                limits.append(UsageLimit(id: id, title: title, unit: .percent, remaining: max(0, 100 - used), resetsAt: reset))
            } else if id == "spend", let limit = window.limitUSD, let used = window.usedUSD,
                      limit.isFinite, used.isFinite, limit > 0, used >= 0 {
                limits.append(UsageLimit(id: id, title: title, unit: .dollars, remaining: max(0, limit - used), limit: limit, resetsAt: reset))
            }
        }
        return limits.isEmpty ? nil : UsageReading(provider: .claude, checkedAt: time, limits: limits)
    }
}

enum OpenRouterQuota {
    private struct Response: Decodable {
        let data: KeyUsage
    }

    private struct KeyUsage: Decodable {
        let limit: Double?
        let limitRemaining: Double?
        let freeModelDailyRequests: FreeRequests?

        enum CodingKeys: String, CodingKey {
            case limit, limitRemaining = "limit_remaining", freeModelDailyRequests = "free_model_daily_requests"
        }
    }

    private struct FreeRequests: Decodable {
        let limit: Int
        let remaining: Int
    }

    static func read() async throws -> [UsageLimit] {
        try decode(await QuotaHTTP.readBearer("https://openrouter.ai/api/v1/key", key: "OPENROUTER_API_KEY"))
    }

    static func decode(_ data: Data) throws -> [UsageLimit] {
        let usage = try JSONDecoder().decode(Response.self, from: data).data
        var limits: [UsageLimit] = []
        if let limit = usage.limit, let remaining = usage.limitRemaining, limit.isFinite, remaining.isFinite,
           limit >= 0, remaining <= limit {
            limits.append(UsageLimit(id: "key-budget", title: "API key budget", unit: .dollars, remaining: max(0, remaining), limit: limit))
        }
        if let free = usage.freeModelDailyRequests, free.limit > 0, (0...free.limit).contains(free.remaining) {
            limits.append(UsageLimit(id: "free-daily", title: "Daily free requests", unit: .requests,
                                     remaining: Double(free.remaining), limit: Double(free.limit)))
        }
        guard !limits.isEmpty else { throw UsageReading.Issue.unsupported }
        return limits
    }
}

enum DeepSeekQuota {
    private struct Response: Decodable {
        let balanceInfos: [Balance]

        enum CodingKeys: String, CodingKey { case balanceInfos = "balance_infos" }
    }

    private struct Balance: Decodable {
        let currency: String
        let totalBalance: String

        enum CodingKeys: String, CodingKey { case currency, totalBalance = "total_balance" }
    }

    static func read() async throws -> [UsageLimit] {
        try decode(await QuotaHTTP.readBearer("https://api.deepseek.com/user/balance", key: "DEEPSEEK_API_KEY"))
    }

    static func decode(_ data: Data) throws -> [UsageLimit] {
        let balances = try JSONDecoder().decode(Response.self, from: data).balanceInfos
        let limits = ["USD", "CNY"].compactMap { currency -> UsageLimit? in
            guard let balance = balances.first(where: { $0.currency == currency }),
                  let amount = Double(balance.totalBalance), amount.isFinite else { return nil }
            return UsageLimit(id: currency, title: "\(currency) API balance", unit: .currency, remaining: amount, currencyCode: currency)
        }
        guard !limits.isEmpty else { throw UsageReading.Issue.unsupported }
        return limits
    }
}
