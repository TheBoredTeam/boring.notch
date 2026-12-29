//
//  SpotifyNetworkingTests.swift
//  boringNotchTests
//

import XCTest
@testable import boringNotch

final class SpotifyNetworkingTests: XCTestCase {
    private let tokens = SpotifyTokens(accessToken: "old", refreshToken: "refresh", expiresAt: .distantPast)

    func testChallengeMatchesRFC7636Example() {
        XCTAssertEqual(
            SpotifyAuthorizationRequest.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
    }

    func testCallbackRequiresMatchingStateAndNoError() throws {
        let request = SpotifyAuthorizationRequest(clientID: "client")
        func code(_ query: String) throws -> String {
            try request.code(from: XCTUnwrap(URL(string: "\(SpotifyAuthorizationRequest.redirectURI)?\(query)")))
        }

        XCTAssertEqual(try code("code=abc&state=\(request.state)"), "abc")
        XCTAssertThrowsError(try code("code=abc&state=wrong"))
        XCTAssertThrowsError(try code("error=access_denied&state=\(request.state)"))
    }

    func testRefreshKeepsRefreshTokenUnlessSpotifyRotatesIt() async throws {
        let kept = try await client(200, #"{"access_token":"new","expires_in":3600}"#)
            .refresh(tokens, clientID: "client")
        XCTAssertEqual(kept.accessToken, "new")
        XCTAssertEqual(kept.refreshToken, "refresh")
        XCTAssertFalse(kept.needsRefresh)

        let rotated = try await client(200, #"{"access_token":"new","expires_in":3600,"refresh_token":"next"}"#)
            .refresh(tokens, clientID: "client")
        XCTAssertEqual(rotated.refreshToken, "next")
    }

    func testOnlyInvalidGrantExpiresSignIn() async {
        await assertRefresh(400, #"{"error":"invalid_grant"}"#, throws: .signInExpired)
        await assertRefresh(503, "", throws: .http(503))
        await assertRefresh(429, "", throws: .rateLimited)
    }

    func testLibraryRequests() async throws {
        let client = client(200, "[true]")

        let isSaved = try await client.isSaved(uri: "spotify:track:1", accessToken: "token")
        XCTAssertTrue(isSaved)
        assertLastRequest("GET", "https://api.spotify.com/v1/me/library/contains?uris=spotify:track:1")

        try await client.setSaved(true, uri: "spotify:track:1", accessToken: "token")
        assertLastRequest("PUT", "https://api.spotify.com/v1/me/library?uris=spotify:track:1")

        try await client.setSaved(false, uri: "spotify:track:1", accessToken: "token")
        assertLastRequest("DELETE", "https://api.spotify.com/v1/me/library?uris=spotify:track:1")
    }

    // MARK: - Helpers

    private func client(_ status: Int, _ body: String) -> SpotifyHTTPClient {
        SpotifyURLProtocolStub.response = (status, body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SpotifyURLProtocolStub.self]
        return SpotifyHTTPClient(session: URLSession(configuration: configuration))
    }

    private func assertRefresh(
        _ status: Int, _ body: String, throws expected: SpotifyError, line: UInt = #line
    ) async {
        do {
            _ = try await client(status, body).refresh(tokens, clientID: "client")
            XCTFail("Expected \(expected)", line: line)
        } catch {
            XCTAssertEqual(error as? SpotifyError, expected, line: line)
        }
    }

    private func assertLastRequest(_ method: String, _ url: String, line: UInt = #line) {
        let request = SpotifyURLProtocolStub.lastRequest
        XCTAssertEqual(request?.httpMethod, method, line: line)
        XCTAssertEqual(request?.url?.absoluteString, url, line: line)
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer token", line: line)
    }
}

private final class SpotifyURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static var response = (status: 200, body: "")
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lastRequest = request
        let response = HTTPURLResponse(
            url: request.url!, statusCode: Self.response.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.response.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
