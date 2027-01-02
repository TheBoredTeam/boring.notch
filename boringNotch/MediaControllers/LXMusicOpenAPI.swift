//
//  LXMusicOpenAPI.swift
//  boringNotch
//
//  LX Music can tell which lyrics it shows itself, if its user has turned on the Open API
//  in its settings: https://lyswhut.github.io/lx-music-doc/desktop/open-api
//

import Foundation

enum LXMusicOpenAPI {
    private struct Status: Decodable {
        let name: String
        let singer: String
        let lyric: String
    }

    /// Other builds of LX Music add something to the identifier.
    static func supports(_ bundleIdentifier: String?) -> Bool {
        bundleIdentifier?.hasPrefix(MediaAppBundleID.lxMusic) == true
    }

    /// The lyrics (LRC) of the song that LX Music plays, empty if it has none.
    /// nil if it does not answer or plays something else.
    static func lyrics(title: String, artist: String, session: URLSession = .shared) async -> String? {
        guard let url = URL(string: "http://127.0.0.1:23330/status?filter=name,singer,lyric") else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)

        // When a song is played for the first time, LX Music has to look them up itself. That can take a while.
        for attempt in 0..<40 {
            guard let (data, _) = try? await session.data(for: request),
                  let status = try? JSONDecoder().decode(Status.self, from: data)
            else { return nil }

            let isThisSong = status.name == title && status.singer == artist
            if isThisSong, !status.lyric.isEmpty { return status.lyric }
            if !isThisSong, attempt > 5 { return nil }

            do { try await Task.sleep(for: .seconds(attempt < 20 ? 0.3 : 1)) } catch { return nil }
        }
        return ""
    }
}
