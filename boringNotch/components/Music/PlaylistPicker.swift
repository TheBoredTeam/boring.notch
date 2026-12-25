//
//  PlaylistPicker.swift
//  boringNotch
//
//  Playlists on Home, and the Spotify settings.
//

import Defaults
import SwiftUI

struct PlaylistPicker: View {
    @ObservedObject private var library = SpotifyLibrary.shared
    @Default(.spotifyPlaylists) private var own
    @Default(.spotifyAdded) private var added

    private var playlists: [SpotifyPlaylist] {
        let addedURIs = Set(added.map(\.uri))
        return added + own.filter { !addedURIs.contains($0.uri) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Playlists").font(.headline).foregroundStyle(.white)
                Spacer()
                if library.status == .loading && playlists.isEmpty { ProgressView().controlSize(.mini) }
            }
            .padding(.horizontal, 6)
            if let error = library.playError {
                Text(error).font(.caption2).foregroundStyle(.orange).padding(.horizontal, 6)
            }
            if playlists.isEmpty { empty } else { list }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .task { await library.refreshIfNeeded() }
    }

    private var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: 2) {
                ForEach(playlists) { playlist in
                    PlaylistRow(playlist: playlist, isStarting: library.startingURI == playlist.uri) { library.play(playlist) }
                }
            }
            .padding(.bottom, 8)
        }
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 12)
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Text(library.status == .notFound ? "Sign in to the Spotify app to see your playlists." : "No playlists yet.")
                .font(.caption)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)
            Button("Open Spotify") { SpotifyLibrary.openApp() }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .frame(height: 24)
                .background(Capsule().fill(.white))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PlaylistRow: View {
    let playlist: SpotifyPlaylist
    let isStarting: Bool
    let onPlay: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 8) {
                PlaylistCover(url: playlist.imageURL)
                    .overlay {
                        if isHovering || isStarting {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.black.opacity(0.5))
                            Image(systemName: isStarting ? "waveform" : "play.fill")
                                .font(.caption)
                                .foregroundStyle(.white)
                                .symbolEffect(.variableColor.iterative, isActive: isStarting)
                        }
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(playlist.name).font(.callout.weight(.medium)).foregroundStyle(.white)
                    Text(playlist.detail).font(.caption2).foregroundStyle(.gray)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(isHovering ? 0.12 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(Motion.quick, value: isHovering)
        .animation(Motion.quick, value: isStarting)
        .accessibilityLabel("Play \(playlist.name)")
    }
}

private struct PlaylistCover: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(.gray.opacity(0.25))
                    .overlay { Image(systemName: "music.note.list").font(.caption2).foregroundStyle(.gray) }
            }
        }
        .frame(width: 30, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

// MARK: - Settings

struct SpotifySettings: View {
    @ObservedObject private var library = SpotifyLibrary.shared
    @Default(.spotifyPlaylists) private var own
    @Default(.spotifyAdded) private var added
    @State private var link = ""
    @State private var linkError: String?
    @State private var isAdding = false

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .showPlaylistButton) { Text("Show playlist button on Home") }
            }
            Section {
                account
            } header: {
                Text("Your playlists")
            } footer: {
                Text("Your playlists come from the Spotify app on this Mac, using the account you're signed in to there. A free account is enough.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Section {
                HStack {
                    TextField("Link", text: $link, prompt: Text("https://open.spotify.com/playlist/…"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(add)
                    Button("Add", action: add).disabled(link.isEmpty || isAdding)
                }
                if let linkError { Text(linkError).font(.caption).foregroundStyle(.orange) }
                ForEach(added) { playlist in
                    HStack {
                        PlaylistCover(url: playlist.imageURL)
                        VStack(alignment: .leading) {
                            Text(playlist.name)
                            Text(playlist.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove", systemImage: "trash") { added.removeAll { $0.uri == playlist.uri } }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("Add by link")
            } footer: {
                Text("For albums, artists and public playlists that aren't in your library. In Spotify, choose Share > Copy link.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Spotify")
        .task { await library.refreshIfNeeded() }
    }

    @ViewBuilder private var account: some View {
        if !own.isEmpty {
            ConnectionRow(state: .on, title: "Connected to the Spotify app", detail: own.count == 1 ? "1 playlist" : "\(own.count) playlists") {
                Button("Refresh") { Task { await library.reload() } }.disabled(library.status == .loading)
            }
        } else if library.status == .loading {
            ConnectionRow(state: .busy, title: "Spotify", detail: "Looking for your playlists…") { EmptyView() }
        } else {
            ConnectionRow(state: .off, title: "No playlists found", detail: "Open Spotify, sign in, then choose Refresh.") {
                Button("Open Spotify") { SpotifyLibrary.openApp() }
                Button("Refresh") { Task { await library.reload() } }
            }
        }
    }

    private func add() {
        guard !isAdding, !link.isEmpty else { return }
        isAdding = true
        linkError = nil
        Task {
            do {
                try await library.add(link)
                link = ""
            } catch {
                linkError = error.localizedDescription
            }
            isAdding = false
        }
    }
}
