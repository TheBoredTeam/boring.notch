//
//  SpotifyAccountSettingsView.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct SpotifyAccountSettingsView: View {
    @ObservedObject private var account = SpotifyAccount.shared
    @Default(.spotifyClientID) private var clientID
    @Default(.spotifyConnected) private var isConnected

    var body: some View {
        Section {
            if isConnected {
                LabeledContent("Connected to Spotify") {
                    Button("Disconnect") { account.disconnect() }
                }
            } else {
                TextField("Client ID", text: $clientID)
                    .disabled(account.isConnecting)
                LabeledContent("Redirect URI") {
                    HStack {
                        Text(SpotifyAuthorizationRequest.redirectURI)
                            .textSelection(.enabled)
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(
                                SpotifyAuthorizationRequest.redirectURI, forType: .string)
                        }
                    }
                }
                HStack {
                    Spacer()
                    if account.isConnecting {
                        ProgressView().controlSize(.small)
                    }
                    Button("Connect to Spotify") {
                        Task { await account.connect() }
                    }
                    .disabled(
                        account.isConnecting
                            || clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            if let error = account.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.caption)
            }
        } header: {
            Text("Liking songs on Spotify")
        } footer: {
            if !isConnected {
                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        "To use the heart button, create an app in the Spotify developer dashboard, add the redirect URI above, select Web API, then paste its Client ID here. Requires Spotify Premium."
                    )
                    .foregroundStyle(.secondary)
                    Link(
                        "Open Spotify developer dashboard",
                        destination: URL(string: "https://developer.spotify.com/dashboard")!)
                }
                .font(.caption)
            }
        }
    }
}
