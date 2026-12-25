//
//  GoogleCalendarManager.swift
//  boringNotch
//
//  Google calendars read straight from Google, without macOS Internet Accounts.
//

import AppKit
import Defaults

struct SavedGoogleCalendar: Codable, Equatable, Defaults.Serializable {
    let id: String
    let title: String
    let color: String?
}

@MainActor
final class GoogleCalendarManager: ObservableObject {
    static let shared = GoogleCalendarManager()
    static let idPrefix = "google:"
    /// Account name of these calendars. Unlike any macOS account, so the two never merge in the account list.
    static let account = "google-sign-in"

    enum Status: Equatable {
        case signedOut
        case signingIn
        case checking
        case connected
        case problem(GoogleError)
    }

    @Published private(set) var status: Status
    @Published private(set) var lastUpdated: Date?
    /// Why the last sign-in attempt failed, while signed out.
    @Published private(set) var signInError: String?

    private let session: GoogleSession
    private let prompt = GoogleSignInPrompt()
    private var events: [String: [EventModel]] = [:]
    private var lastAttempt: Date?
    private var signInCount = 0

    // The wheel in the calendar view spans 7 days back to 14 ahead.
    private static let daysBack = 8, daysAhead = 16
    private static let freshness: TimeInterval = 120

    init(session: GoogleSession = GoogleSession()) {
        self.session = session
        status = Defaults[.googleAccountEmail] == nil ? .signedOut : .checking
    }

    var email: String? { Defaults[.googleAccountEmail] }

    /// Saved between launches, so the chosen account still applies before Google has answered.
    var calendars: [CalendarModel] {
        Defaults[.googleCalendars].map {
            CalendarModel(
                id: Self.idPrefix + $0.id, account: Self.account, title: $0.title,
                color: $0.color.flatMap(NSColor.init(hex:)) ?? .systemBlue, isSubscribed: false, isReminder: false)
        }
    }

    // MARK: - Signing in and out

    func signIn() async -> Bool {
        guard let client = GoogleClient(Defaults[.googleClientID]), status != .signingIn else { return false }
        let previous = status
        signInError = nil
        status = .signingIn
        do {
            let request = GoogleSignInRequest(client: client)
            let code = try request.code(from: try await prompt.callbackURL(for: request))
            return try await completeSignIn(request, code: code)
        } catch {
            status = previous
            let problem = error as? GoogleError ?? .failed(error.localizedDescription)
            signInError = problem == .cancelled ? nil : problem.localizedDescription
            return false
        }
    }

    func completeSignIn(_ request: GoogleSignInRequest, code: String) async throws -> Bool {
        try await session.finishSignIn(request, code: code)
        signInCount += 1
        events = [:]
        Defaults[.googleCalendars] = []
        // Replaced by the real address as soon as the calendars load.
        Defaults[.googleAccountEmail] = "Google"
        await refresh(force: true)
        return true
    }

    func cancelSignIn() { prompt.cancel() }

    func signOut() async {
        signInCount += 1
        Defaults[.googleAccountEmail] = nil
        Defaults[.googleCalendars] = []
        events = [:]
        lastUpdated = nil
        lastAttempt = nil
        signInError = nil
        status = .signedOut
        await session.signOut()
    }

    // MARK: - Loading

    func events(from start: Date, to end: Date, calendars ids: [String]) -> [EventModel] {
        ids.flatMap { events[$0] ?? [] }.filter {
            $0.start < end && ($0.end > start || ($0.start == $0.end && $0.start >= start))
        }
    }

    /// Reloads when the last load is more than two minutes old. Returns whether anything was reloaded.
    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        guard email != nil else { return false }
        if !force, let lastAttempt, Date().timeIntervalSince(lastAttempt) < Self.freshness { return false }
        lastAttempt = Date()
        let account = signInCount
        do {
            let list = try await loadCalendarList()
            let dayStart = Calendar.current.startOfDay(for: Date())
            guard let from = Calendar.current.date(byAdding: .day, value: -Self.daysBack, to: dayStart),
                  let to = Calendar.current.date(byAdding: .day, value: Self.daysAhead, to: dayStart) else { return false }
            let loaded = try await withThrowingTaskGroup(of: (String, [GoogleEvent]).self) { group in
                for item in list {
                    group.addTask { [session] in (item.id, try await Self.loadEvents(session, item.id, from, to)) }
                }
                return try await group.reduce(into: [String: [GoogleEvent]]()) { $0[$1.0] = $1.1 }
            }
            // Signed out, or in to another account, while this was loading.
            guard account == signInCount else { return false }

            // The main calendar's ID is the account's address.
            Defaults[.googleAccountEmail] = list.first { $0.primary == true }?.id ?? email
            Defaults[.googleCalendars] = list.map {
                SavedGoogleCalendar(id: $0.id, title: $0.summaryOverride ?? $0.summary ?? $0.id, color: $0.backgroundColor)
            }
            let models = Dictionary(uniqueKeysWithValues: calendars.map { ($0.id, $0) })
            events = Dictionary(uniqueKeysWithValues: loaded.map { id, items in
                let key = Self.idPrefix + id
                return (key, items.compactMap { item in models[key].flatMap { EventModel(from: item, calendar: $0) } })
            })
            lastUpdated = Date()
            status = .connected
        } catch {
            guard account == signInCount else { return false }
            status = .problem(error as? GoogleError ?? .failed(error.localizedDescription))
        }
        return true
    }

    private nonisolated static var endpoint: URLComponents {
        var url = URLComponents()
        url.scheme = "https"
        url.host = "www.googleapis.com"
        return url
    }

    private func loadCalendarList() async throws -> [GoogleCalendarList.Item] {
        var items: [GoogleCalendarList.Item] = [], page: String?
        repeat {
            var url = Self.endpoint
            url.path = "/calendar/v3/users/me/calendarList"
            url.queryItems = [URLQueryItem(name: "maxResults", value: "250")] + (page.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            guard let address = url.url else { break }
            let list = try await session.get(GoogleCalendarList.self, address)
            items += list.items ?? []
            page = list.nextPageToken
        } while page != nil
        return items.sorted { ($0.primary ?? false) && !($1.primary ?? false) }
    }

    private nonisolated static func loadEvents(_ session: GoogleSession, _ id: String, _ from: Date, _ to: Date) async throws -> [GoogleEvent] {
        var items: [GoogleEvent] = [], page: String?
        let format = ISO8601DateFormatter()
        repeat {
            var url = endpoint
            // IDs contain "@" and "#".
            url.percentEncodedPath = "/calendar/v3/calendars/\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id)/events"
            url.queryItems = [
                URLQueryItem(name: "timeMin", value: format.string(from: from)),
                URLQueryItem(name: "timeMax", value: format.string(from: to)),
                URLQueryItem(name: "singleEvents", value: "true"),
                URLQueryItem(name: "maxResults", value: "2500"),
            ] + (page.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            guard let address = url.url else { break }
            let list = try await session.get(GoogleEventList.self, address)
            items += list.items ?? []
            page = list.nextPageToken
        } while page != nil
        return items
    }
}

// MARK: - Google's replies

struct GoogleCalendarList: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let id: String
        let summary: String?
        let summaryOverride: String?
        let backgroundColor: String?
        let primary: Bool?
    }
    let items: [Item]?
    let nextPageToken: String?
}

struct GoogleEventList: Decodable, Sendable {
    let items: [GoogleEvent]?
    let nextPageToken: String?
}

struct GoogleEvent: Decodable, Sendable {
    struct Moment: Decodable, Sendable {
        let date: String?
        let dateTime: String?
    }
    struct Attendee: Decodable, Sendable {
        let email: String?
        let displayName: String?
        let responseStatus: String?
        let organizer: Bool?
        let `self`: Bool?
    }
    let id: String
    let status: String?
    let summary: String?
    let description: String?
    let location: String?
    let htmlLink: String?
    let eventType: String?
    let recurringEventId: String?
    let start: Moment?
    let end: Moment?
    let attendees: [Attendee]?
}

extension EventModel {
    init?(from event: GoogleEvent, calendar: CalendarModel) {
        // Working location is a marker on the day, not an event.
        guard event.status != "cancelled", event.eventType != "workingLocation",
              let start = event.start?.value, let end = event.end?.value else { return nil }
        let people = event.attendees ?? []
        self.init(
            id: "\(calendar.id):\(event.id)",
            start: start,
            end: end,
            title: event.summary ?? "(No title)",
            location: event.location,
            notes: event.description,
            url: event.htmlLink.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil },
            isAllDay: event.start?.date != nil,
            type: event.eventType == "birthday" ? .birthday : .event(.init(google: people.first { $0.`self` == true }?.responseStatus)),
            calendar: calendar,
            participants: people.map {
                Participant(
                    name: $0.displayName ?? $0.email ?? "", status: .init(google: $0.responseStatus),
                    isOrganizer: $0.organizer ?? false, isCurrentUser: $0.`self` ?? false)
            },
            timeZone: nil,
            hasRecurrenceRules: event.recurringEventId != nil,
            priority: nil,
            meetingLink: MeetingLinkDetector.detect(url: nil, location: event.location, notes: event.description)
        )
    }
}

private extension AttendanceStatus {
    init(google status: String?) {
        switch status {
        case "accepted": self = .accepted
        case "tentative": self = .maybe
        case "declined": self = .declined
        case "needsAction": self = .pending
        default: self = .unknown
        }
    }
}

private extension GoogleEvent.Moment {
    /// All-day dates have no time zone: they mean that day wherever you are.
    var value: Date? {
        if let dateTime { return ISO8601DateFormatter().date(from: dateTime) }
        guard let parts = date?.split(separator: "-").compactMap({ Int($0) }), parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

private extension NSColor {
    convenience init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
