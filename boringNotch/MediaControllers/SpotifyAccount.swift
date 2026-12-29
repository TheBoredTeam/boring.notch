//
//  SpotifyAccount.swift
//  boringNotch
//

import AppKit
import AuthenticationServices
import Defaults
import Security

/// The user's Spotify sign-in. Playback runs over AppleScript, which can't like songs,
/// so liking goes through the Spotify Web API and needs this.
@MainActor
final class SpotifyAccount: NSObject, ObservableObject {
    static let shared = SpotifyAccount()

    @Published private(set) var isConnecting = false
    @Published private(set) var errorMessage: String?

    private let client: SpotifyHTTPClient
    private let store: SpotifyTokenStore
    private var tokens: SpotifyTokens?
    private var refreshTask: Task<SpotifyTokens, Error>?
    private var webSession: ASWebAuthenticationSession?

    init(client: SpotifyHTTPClient = .init(), store: SpotifyTokenStore = .keychain) {
        self.client = client
        self.store = store
    }

    // MARK: - Connecting

    func connect() async {
        guard !isConnecting else { return }
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }

        let clientID = Defaults[.spotifyClientID].trimmingCharacters(in: .whitespacesAndNewlines)
        let request = SpotifyAuthorizationRequest(clientID: clientID)
        do {
            let callback = try await openSignIn(request.url)
            let code = try request.code(from: callback)
            let newTokens = try await client.exchangeCode(
                code, verifier: request.verifier, clientID: clientID)
            try store.save(newTokens)
            tokens = newTokens
            Defaults[.spotifyClientID] = clientID
            Defaults[.spotifyConnected] = true
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // The user closed the sign-in window.
        } catch {
            report(error)
        }
    }

    func disconnect() {
        endSession()
        store.delete()
        errorMessage = nil
    }

    private func endSession() {
        refreshTask?.cancel()
        refreshTask = nil
        tokens = nil
        Defaults[.spotifyConnected] = false
    }

    private func openSignIn(_ url: URL) async throws -> URL {
        defer { webSession = nil }
        return try await withCheckedThrowingContinuation { continuation in
            // The system may call this off the main thread.
            let completion: @Sendable (URL?, Error?) -> Void = { callback, error in
                if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(
                        throwing: error ?? SpotifyError.signInFailed("no response"))
                }
            }
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: SpotifyAuthorizationRequest.callbackScheme,
                completionHandler: completion
            )
            session.presentationContextProvider = self
            webSession = session
            // A failed start also reports through the completion handler.
            session.start()
        }
    }

    // MARK: - Library

    func isSaved(uri: String) async throws -> Bool {
        try await authorized { [client] in try await client.isSaved(uri: uri, accessToken: $0) }
    }

    func setSaved(_ saved: Bool, uri: String) async throws {
        try await authorized { [client] in
            try await client.setSaved(saved, uri: uri, accessToken: $0)
        }
        errorMessage = nil
    }

    func report(_ error: Error) {
        NSLog("[Spotify] \(error.localizedDescription)")
        errorMessage = error.localizedDescription
    }

    // MARK: - Tokens

    private func authorized<T: Sendable>(
        _ request: @Sendable (String) async throws -> T
    ) async throws -> T {
        let current = try await validTokens()
        do {
            return try await request(current.accessToken)
        } catch SpotifyError.unauthorized {
            return try await request(try await validTokens(replacing: current).accessToken)
        }
    }

    /// - Parameter rejected: tokens Spotify just refused, which are refreshed even if they look current.
    private func validTokens(replacing rejected: SpotifyTokens? = nil) async throws -> SpotifyTokens {
        guard Defaults[.spotifyConnected] else { throw SpotifyError.notConnected }

        // Refreshing can invalidate the old refresh token, so callers share a single refresh.
        if let refreshTask { return try await refreshTask.value }

        let current = try loadTokens()
        guard current.needsRefresh || current == rejected else { return current }

        let task = Task { try await refresh(current) }
        refreshTask = task
        defer { if refreshTask == task { refreshTask = nil } }
        return try await task.value
    }

    private func loadTokens() throws -> SpotifyTokens {
        if let tokens { return tokens }
        do {
            let loaded = try store.load()
            tokens = loaded
            return loaded
        } catch {
            // Ends the session so a denied keychain prompt isn't shown again on every song.
            endSession()
            report(error)
            throw error
        }
    }

    private func refresh(_ current: SpotifyTokens) async throws -> SpotifyTokens {
        do {
            let refreshed = try await client.refresh(current, clientID: Defaults[.spotifyClientID])
            // The user may have disconnected while the request was running.
            try Task.checkCancellation()
            tokens = refreshed
            try store.save(refreshed)
            return refreshed
        } catch SpotifyError.signInExpired {
            try Task.checkCancellation()
            disconnect()
            report(SpotifyError.signInExpired)
            throw SpotifyError.signInExpired
        }
    }
}

extension SpotifyAccount: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? NSApp.mainWindow ?? ASPresentationAnchor()
    }
}

// MARK: - Storage

struct SpotifyTokenStore: Sendable {
    var load: @Sendable () throws -> SpotifyTokens
    var save: @Sendable (SpotifyTokens) throws -> Void
    var delete: @Sendable () -> Void

    private static var keychainQuery: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "theboringteam.boringnotch.spotify",
            kSecAttrAccount: "tokens",
        ]
    }

    static let keychain: SpotifyTokenStore = {
        return SpotifyTokenStore(
            load: {
                var result: CFTypeRef?
                let status = SecItemCopyMatching(
                    keychainQuery.merging([kSecReturnData: true]) { $1 } as CFDictionary, &result)
                guard status == errSecSuccess, let data = result as? Data else {
                    throw SpotifyError.keychain(status)
                }
                return try JSONDecoder().decode(SpotifyTokens.self, from: data)
            },
            save: { tokens in
                let data = try JSONEncoder().encode(tokens)
                var status = SecItemUpdate(
                    keychainQuery as CFDictionary, [kSecValueData: data] as CFDictionary)
                if status == errSecItemNotFound {
                    status = SecItemAdd(
                        keychainQuery.merging([kSecValueData: data]) { $1 } as CFDictionary, nil)
                }
                guard status == errSecSuccess else { throw SpotifyError.keychain(status) }
            },
            delete: { SecItemDelete(keychainQuery as CFDictionary) }
        )
    }()
}
