//
//  SpotifyNetworking.swift
//  boringNotch
//

import CryptoKit
import Foundation

// MARK: - Models

struct SpotifyTokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date

    /// Refreshes slightly early so a token can't expire mid-request.
    var needsRefresh: Bool { expiresAt.timeIntervalSinceNow < 60 }
}

enum SpotifyError: Error, LocalizedError, Equatable {
    case notConnected
    case signInExpired
    case signInFailed(String)
    case forbidden
    case rateLimited
    case unauthorized
    case http(Int)
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return String(localized: "Spotify isn't connected.")
        case .signInExpired:
            return String(localized: "Your Spotify sign-in expired. Connect again to like songs.")
        case .signInFailed(let reason):
            return String(localized: "Spotify sign-in failed: \(reason)")
        case .forbidden:
            return String(localized: "Spotify refused the request. The Spotify app's owner needs Premium, and other accounts must be added under User Management in the Spotify dashboard.")
        case .rateLimited:
            return String(localized: "Spotify is receiving too many requests. Try again later.")
        case .unauthorized:
            return String(localized: "Spotify didn't accept the sign-in. Try connecting again.")
        case .http(let code):
            return String(localized: "Spotify returned an error (\(code)).")
        case .keychain(let status):
            return String(localized: "Couldn't access the Spotify sign-in in your keychain (\(Int(status))).")
        }
    }
}

// MARK: - PKCE

struct SpotifyAuthorizationRequest {
    static let callbackScheme = "boringnotch-spotify"
    static let redirectURI = "boringnotch-spotify://callback"
    static let scopes = "user-library-read user-library-modify"

    let clientID: String
    let verifier = Self.randomToken()
    let state = Self.randomToken()

    var url: URL {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: Self.challenge(for: verifier)),
        ]
        return components.url!
    }

    func code(from callback: URL) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        guard value("state") == state else {
            throw SpotifyError.signInFailed("state mismatch")
        }
        if let error = value("error") {
            throw SpotifyError.signInFailed(error)
        }
        guard let code = value("code"), !code.isEmpty else {
            throw SpotifyError.signInFailed("no code returned")
        }
        return code
    }

    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func randomToken() -> String {
        base64URL(SymmetricKey(size: .init(bitCount: 512)).withUnsafeBytes { Data($0) })
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - HTTP Client

struct SpotifyHTTPClient: Sendable {
    let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: Tokens

    func exchangeCode(_ code: String, verifier: String, clientID: String) async throws -> SpotifyTokens {
        try await requestTokens([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": SpotifyAuthorizationRequest.redirectURI,
            "client_id": clientID,
            "code_verifier": verifier,
        ], currentRefreshToken: nil)
    }

    func refresh(_ tokens: SpotifyTokens, clientID: String) async throws -> SpotifyTokens {
        try await requestTokens([
            "grant_type": "refresh_token",
            "refresh_token": tokens.refreshToken,
            "client_id": clientID,
        ], currentRefreshToken: tokens.refreshToken)
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let expires_in: Double
        let refresh_token: String?
    }

    private struct TokenErrorResponse: Decodable {
        let error: String
        let error_description: String?
    }

    private func requestTokens(
        _ form: [String: String],
        currentRefreshToken: String?
    ) async throws -> SpotifyTokens {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.map { "\($0)=\(Self.formEncode($1))" }.joined(separator: "&").utf8)

        let (data, response) = try await session.data(for: request)
        do {
            try Self.validate(response)
        } catch SpotifyError.http(let status) {
            guard let body = try? JSONDecoder().decode(TokenErrorResponse.self, from: data) else {
                throw SpotifyError.http(status)
            }
            if body.error == "invalid_grant", currentRefreshToken != nil {
                throw SpotifyError.signInExpired
            }
            throw SpotifyError.signInFailed(body.error_description ?? body.error)
        }

        let decoded = try JSONDecoder().decode(TokenResponse.self, from: data)
        // Spotify only sometimes rotates the refresh token; otherwise the current one stays valid.
        guard let refreshToken = decoded.refresh_token ?? currentRefreshToken else {
            throw SpotifyError.signInFailed("no refresh token returned")
        }
        return SpotifyTokens(
            accessToken: decoded.access_token,
            refreshToken: refreshToken,
            expiresAt: Date().addingTimeInterval(decoded.expires_in)
        )
    }

    // MARK: Library

    func isSaved(uri: String, accessToken: String) async throws -> Bool {
        let data = try await library("/contains", method: "GET", uri: uri, accessToken: accessToken)
        return try JSONDecoder().decode([Bool].self, from: data).first ?? false
    }

    func setSaved(_ saved: Bool, uri: String, accessToken: String) async throws {
        _ = try await library("", method: saved ? "PUT" : "DELETE", uri: uri, accessToken: accessToken)
    }

    private func library(
        _ path: String,
        method: String,
        uri: String,
        accessToken: String
    ) async throws -> Data {
        var components = URLComponents(string: "https://api.spotify.com/v1/me/library\(path)")!
        components.queryItems = [URLQueryItem(name: "uris", value: uri)]
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        try Self.validate(response)
        return data
    }

    // MARK: Helpers

    private static func validate(_ response: URLResponse) throws {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200..<300: return
        case 401: throw SpotifyError.unauthorized
        case 403: throw SpotifyError.forbidden
        case 429: throw SpotifyError.rateLimited
        default: throw SpotifyError.http(status)
        }
    }

    private static func formEncode(_ value: String) -> String {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }
}
