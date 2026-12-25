import Defaults
import SakinaKit
import SwiftUI

struct QuranSettingsView: View {
    @Default(.showsVerses) private var showsVerses
    @Default(.enableLyrics) private var showsLyrics
    @Default(.defaultReciter) private var defaultReciter

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $showsVerses) {
                    Text("Verses with recitation")
                    Text("In Sakina, or from Spotify and Music")
                }
                Toggle(isOn: $showsLyrics) {
                    Text("Song lyrics")
                    Text("Sends title, artist, album and length to LRCLIB. With Now Playing, this covers anything that plays, even a browser video")
                }
                Picker("Default reciter", selection: reciter) {
                    ForEach(Recitations.reciters) { reciter in
                        Text(reciter.name.text(in: CityCatalog.language)).tag(reciter.id)
                    }
                }
            }
            Section {
                credit("Text", source: "Quran text from the Tanzil Project, tanzil.net", address: "https://tanzil.net")
                credit(
                    "Recitations", source: "Recitations and verse times from mp3quran.net",
                    address: "https://www.mp3quran.net"
                )
                credit("Lyrics", source: "Song lyrics from lrclib.net", address: "https://lrclib.net")
            } header: {
                Text("Credits")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Quran and lyrics")
    }

    private var reciter: Binding<Reciter.ID> {
        Binding {
            (Recitations.reciters.first { $0.id == defaultReciter } ?? Recitations.reciters[0]).id
        } set: {
            defaultReciter = $0
        }
    }

    private func credit(_ title: LocalizedStringKey, source: LocalizedStringKey, address: String) -> some View {
        LabeledContent {
            Link("Open", destination: URL(string: address)!)
                .buttonStyle(.bordered)
                .accessibilityLabel(Text("Open \(Text(title))"))
        } label: {
            Text(title)
            Text(source)
        }
    }
}
