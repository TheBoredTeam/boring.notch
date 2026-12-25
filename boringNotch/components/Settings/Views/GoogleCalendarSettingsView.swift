//
//  GoogleCalendarSettingsView.swift
//  boringNotch
//
//  Signing in to Google Calendar directly, without macOS Internet Accounts.
//

import Defaults
import SwiftUI

struct GoogleAccountSection: View {
    @ObservedObject private var calendarManager = CalendarManager.shared
    @ObservedObject private var google = GoogleCalendarManager.shared
    @Default(.googleClientID) private var clientID
    @State private var isShowingSetup = false

    private var isSetUp: Bool { GoogleClient(clientID) != nil }
    private var count: String {
        google.calendars.count == 1 ? "1 calendar" : "\(google.calendars.count) calendars"
    }

    var body: some View {
        Section {
            row
            if google.email == nil {
                DisclosureGroup(isSetUp ? "Google setup" : "One-time Google setup", isExpanded: $isShowingSetup) { setup }
            }
        } header: {
            Text("Google Calendar")
        } footer: {
            if google.email == nil {
                Text("""
                    You can sign in with any Google account, including a school or work one. \
                    If Google says the app is blocked, that school or workplace has to allow it first.
                    """)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .onAppear { isShowingSetup = !isSetUp }
    }

    @ViewBuilder private var row: some View {
        switch google.status {
        case .signedOut:
            ConnectionRow(
                state: google.signInError == nil ? .off : .warning,
                title: "Not connected",
                detail: google.signInError ?? (isSetUp
                    ? "Sign in with your browser. The notch can only read your calendar."
                    : "Finish the one-time setup below, then sign in.")
            ) {
                Button("Sign in with Google") { Task { await calendarManager.connectGoogle() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!isSetUp)
            }
        case .signingIn:
            ConnectionRow(state: .busy, title: "Waiting for Google", detail: "Finish signing in in your browser.") {
                Button("Cancel") { google.cancelSignIn() }
            }
        case .checking:
            ConnectionRow(state: .busy, title: google.email ?? "Google", detail: "Checking the connection…") { signOut }
        case .connected:
            ConnectionRow(
                state: .on,
                title: "Connected as \(google.email ?? "Google")",
                detail: count + (google.lastUpdated.map { ", updated at \($0.formatted(date: .omitted, time: .shortened))" } ?? "")
            ) { signOut }
        case .problem(let error):
            ConnectionRow(
                state: .warning,
                title: error == .offline ? "Signed in, but offline" : "Google needs attention",
                detail: error.localizedDescription
            ) {
                switch error {
                case .signInExpired, .denied:
                    Button("Sign in again") { Task { await calendarManager.connectGoogle() } }
                        .disabled(!isSetUp)
                case .calendarAPIDisabled:
                    if let url = GoogleSetupLink.calendarAPI { Link("Turn on", destination: url) }
                    Button("Try again") { Task { await calendarManager.retryGoogle() } }
                default:
                    Button("Try again") { Task { await calendarManager.retryGoogle() } }
                }
                signOut
            }
        }
    }

    private var signOut: some View {
        Button("Sign out") { Task { await calendarManager.disconnectGoogle() } }
    }

    @ViewBuilder private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            step(1, "Register the notch with a **personal** Google account. Choose **External** as the audience.") {
                if let url = GoogleSetupLink.overview { Link("Open Google", destination: url) }
            }
            step(2, "Under Audience, click **Publish app**. Otherwise Google signs you out every 7 days.") {
                if let url = GoogleSetupLink.audience { Link("Open Audience", destination: url) }
            }
            step(3, "Turn on the Google Calendar API for the same project.") {
                if let url = GoogleSetupLink.calendarAPI { Link("Open API page", destination: url) }
            }
            step(4, "Create a client. Choose **iOS**, with the bundle ID `\(bundleIdentifier)`") {
                Button("Copy ID") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(bundleIdentifier, forType: .string)
                }
                if let url = GoogleSetupLink.clients { Link("Open Clients", destination: url) }
            }
            step(5, "Paste the client ID Google gives you:") { EmptyView() }
            TextField("Client ID", text: $clientID, prompt: Text("1234-abc.apps.googleusercontent.com"))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
            if !clientID.isEmpty {
                Label(
                    isSetUp ? "That's a valid client ID. You can sign in now." : "That doesn't look like a client ID. It ends in .apps.googleusercontent.com",
                    systemImage: isSetUp ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(isSetUp ? .green : .orange)
            }
        }
        .padding(.vertical, 4)
    }

    private func step(_ number: Int, _ text: LocalizedStringKey, @ViewBuilder action: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(number).").foregroundStyle(.secondary).monospacedDigit()
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            action()
        }
        .font(.callout)
    }
}

private enum GoogleSetupLink {
    static let overview = URL(string: "https://console.cloud.google.com/auth/overview")
    static let audience = URL(string: "https://console.cloud.google.com/auth/audience")
    static let clients = URL(string: "https://console.cloud.google.com/auth/clients")
    static let calendarAPI = URL(string: "https://console.cloud.google.com/apis/library/calendar-json.googleapis.com")
}

/// Limits the calendar to one account, when there is more than one.
struct CalendarAccountPicker: View {
    @ObservedObject private var calendarManager = CalendarManager.shared

    var body: some View {
        if choices.count > 1 || calendarManager.activeCalendarAccount != nil {
            Section {
                Picker("Show events from", selection: Binding(
                    get: { calendarManager.activeCalendarAccount },
                    set: { account in Task { await calendarManager.setCalendarAccount(account) } }
                )) {
                    Text("All accounts").tag(String?.none)
                    ForEach(choices, id: \.self) { account in
                        Text(calendarManager.title(forAccount: account)).tag(String?.some(account))
                    }
                }
            }
        }
    }

    private var choices: [String] {
        Set(calendarManager.calendarAccounts + [calendarManager.activeCalendarAccount].compactMap { $0 }).sorted()
    }
}
