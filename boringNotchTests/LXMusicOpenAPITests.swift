//
//  LXMusicOpenAPITests.swift
//  boringNotchTests
//

import XCTest
@testable import boringNotch

final class LXMusicOpenAPITests: XCTestCase {
    private let lyrics = "[00:01.00]First line\n[00:04.50]Second line"

    func testReturnsLyricsOfTheSong() async {
        let session = LXMusicMock.session(answers: [.init(name: "Song", singer: "Singer", lyric: lyrics)])

        let result = await LXMusicOpenAPI.lyrics(title: "Song", artist: "Singer", session: session)

        XCTAssertEqual(result, lyrics)
        XCTAssertEqual(LXMusicMock.requests.map(\.absoluteString), ["http://127.0.0.1:23330/status?filter=name,singer,lyric"])
    }

    func testWaitsUntilLXMusicHasFoundThem() async {
        let session = LXMusicMock.session(answers: [
            .init(name: "Previous song", singer: "Singer", lyric: "[00:01.00]Not this one"),
            .init(name: "Song", singer: "Singer", lyric: ""),
            .init(name: "Song", singer: "Singer", lyric: lyrics)
        ])

        let result = await LXMusicOpenAPI.lyrics(title: "Song", artist: "Singer", session: session)

        XCTAssertEqual(result, lyrics)
        XCTAssertEqual(LXMusicMock.requests.count, 3)
    }

    func testIgnoresAnotherSong() async {
        let session = LXMusicMock.session(answers: [.init(name: "Song", singer: "Somebody else", lyric: lyrics)])

        let result = await LXMusicOpenAPI.lyrics(title: "Song", artist: "Singer", session: session)

        XCTAssertNil(result)
    }

    func testReturnsNilWithoutOpenAPI() async {
        let session = LXMusicMock.session(answers: [])

        let result = await LXMusicOpenAPI.lyrics(title: "Song", artist: "Singer", session: session)

        XCTAssertNil(result)
        XCTAssertEqual(LXMusicMock.requests.count, 1)
    }

    func testStopsWhenCancelled() async {
        let session = LXMusicMock.session(answers: [.init(name: "Song", singer: "Singer", lyric: "")])

        let task = Task { await LXMusicOpenAPI.lyrics(title: "Song", artist: "Singer", session: session) }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()
        let result = await task.value

        XCTAssertNil(result)
        XCTAssertEqual(LXMusicMock.requests.count, 1)
    }

    func testSupportsEveryBuildOfLXMusic() {
        XCTAssertTrue(LXMusicOpenAPI.supports("cn.toside.music.desktop"))
        XCTAssertTrue(LXMusicOpenAPI.supports("cn.toside.music.desktop.beta"))
        XCTAssertFalse(LXMusicOpenAPI.supports("com.apple.Music"))
        XCTAssertFalse(LXMusicOpenAPI.supports(nil))
    }
}

/// Answers instead of LX Music, one after the other. The last answer is repeated; without any, there is no server.
private final class LXMusicMock: URLProtocol {
    struct Answer: Encodable {
        let name: String
        let singer: String
        let lyric: String
    }

    nonisolated(unsafe) private static var answers: [Answer] = []
    nonisolated(unsafe) private(set) static var requests: [URL] = []

    static func session(answers: [Answer]) -> URLSession {
        self.answers = answers
        requests = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LXMusicMock.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.requests.append(url)
        guard let answer = Self.answers.count > 1 ? Self.answers.removeFirst() : Self.answers.first,
              let data = try? JSONEncoder().encode(answer),
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
