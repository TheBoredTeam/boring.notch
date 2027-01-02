//
//  SpotifyLibrary.swift
//  boringNotch
//
//  Playlists to pick from: the ones in the Spotify app, and any added by link.
//

import AppKit
import Defaults

struct SpotifyPlaylist: Codable, Hashable, Identifiable, Defaults.Serializable {
    let uri: String
    var name: String
    var detail: String
    var imageURL: URL?
    var id: String { uri }
}

enum SpotifyError: LocalizedError {
    case offline, notALink, unavailable

    var errorDescription: String? {
        switch self {
        case .offline: "Can't reach Spotify right now."
        case .notALink: "That isn't a Spotify playlist, album or artist link."
        case .unavailable: "That link couldn't be opened. Check that the playlist is public."
        }
    }
}

@MainActor
final class SpotifyLibrary: ObservableObject {
    static let shared = SpotifyLibrary()

    enum Status { case idle, loading, notFound }

    @Published private(set) var status = Status.idle
    @Published private(set) var startingURI: String?
    @Published private(set) var playError: String?

    private var lastLoaded = Date.distantPast
    private var lastRenewed = Date.distantPast

    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") != nil }

    private init() {}

    static func openApp() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - From the Spotify app

    /// Reading the app's own list is quick, so it's done nearly every time the playlists are shown.
    func refreshIfNeeded() async {
        if Date().timeIntervalSince(lastLoaded) > 15 { await reload() }
        // Covers of added links stop working within a day.
        guard Date().timeIntervalSince(lastRenewed) > 1800 else { return }
        lastRenewed = Date()
        for saved in Defaults[.spotifyAdded] {
            guard let fresh = try? await Self.lookUp(saved.uri),
                  let index = Defaults[.spotifyAdded].firstIndex(where: { $0.uri == saved.uri }) else { continue }
            Defaults[.spotifyAdded][index] = fresh
        }
    }

    func reload() async {
        guard status != .loading else { return }
        status = .loading
        lastLoaded = Date()
        guard let stored = await XPCHelperClient.shared.spotifyPlaylists() else {
            // Keep showing the last list: Spotify may only be busy with its files.
            status = Defaults[.spotifyPlaylists].isEmpty ? .notFound : .idle
            return
        }
        let known = Dictionary(Defaults[.spotifyPlaylists].map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        var found: [SpotifyPlaylist] = []
        for item in stored {
            if let name = item.name {
                found.append(SpotifyPlaylist(uri: item.uri, name: name, detail: Self.detail(item), imageURL: item.imageURL))
            } else if let saved = known[item.uri] {
                found.append(saved)
            } else if let preview = try? await Self.lookUp(item.uri) {
                found.append(preview)
            }
        }
        if found != Defaults[.spotifyPlaylists] { Defaults[.spotifyPlaylists] = found }
        status = .idle
    }

    private static func detail(_ item: HelperPlaylist) -> String {
        guard let count = item.count else { return "Playlist" }
        let noun = item.isEpisodes ? "episode" : "song"
        return count == 1 ? "1 \(noun)" : "\(count) \(noun)s"
    }

    // MARK: - Added by link

    /// Reads a share link or URI for a playlist, album or artist.
    nonisolated static func uri(from text: String) -> String? {
        let pattern = #/(playlist|album|artist)[/:]([A-Za-z0-9]{22})(?![A-Za-z0-9])/#
        guard text.contains("spotify"), let match = text.firstMatch(of: pattern) else { return nil }
        return "spotify:\(match.1):\(match.2)"
    }

    func add(_ text: String) async throws {
        guard let uri = Self.uri(from: text) else { throw SpotifyError.notALink }
        guard !Defaults[.spotifyAdded].contains(where: { $0.uri == uri }) else { return }
        let playlist = try await Self.lookUp(uri)
        Defaults[.spotifyAdded].append(playlist)
    }

    /// Spotify's public preview service gives a name and cover without signing in.
    private nonisolated static func lookUp(_ uri: String) async throws -> SpotifyPlaylist {
        struct Preview: Decodable { let title: String; let thumbnail_url: URL? }
        let parts = uri.split(separator: ":")
        var components = URLComponents()
        components.scheme = "https"
        components.host = "open.spotify.com"
        components.path = "/oembed"
        components.queryItems = [URLQueryItem(name: "url", value: "https://open.spotify.com/\(parts[1])/\(parts[2])")]
        guard let url = components.url else { throw SpotifyError.notALink }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let preview = try? JSONDecoder().decode(Preview.self, from: data) else {
                throw SpotifyError.unavailable
            }
            return SpotifyPlaylist(uri: uri, name: preview.title, detail: parts[1].capitalized, imageURL: preview.thumbnail_url)
        } catch is URLError {
            throw SpotifyError.offline
        }
    }

    // MARK: - Playing

    func play(_ playlist: SpotifyPlaylist) {
        // The URI goes into a script, so accept nothing but the expected form.
        guard playlist.uri.range(of: "^spotify:(playlist|album|artist):[A-Za-z0-9]{22}$", options: .regularExpression) != nil else { return }
        startingURI = playlist.uri
        playError = nil
        Task {
            do {
                try await AppleScriptHelper.executeVoid("tell application id \"com.spotify.client\" to play track \"\(playlist.uri)\"")
            } catch {
                let code = (error as NSError).userInfo[NSAppleScript.errorNumber] as? Int
                playError = code == Int(errAEEventNotPermitted)
                    ? "Allow Spotify for the notch in System Settings > Privacy & Security > Automation."
                    : "Spotify couldn't play that."
            }
            try? await Task.sleep(for: .seconds(1))
            if startingURI == playlist.uri { startingURI = nil }
        }
    }
}
