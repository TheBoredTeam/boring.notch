import Defaults
import LaunchAtLogin
import SakinaKit
import SwiftUI

struct AdhanSettingsSection: View {
    @Default(.adhanVolume) private var volume
    @Default(.adhanVoice) private var voice

    private let controller = AdhanController.shared
    private let prayers: [SakinaPrayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    var body: some View {
        Section {
            ForEach(prayers, id: \.self) { prayer in
                PrayerAlertModePicker(prayer: prayer)
            }
            LabeledContent("Volume") {
                HStack(spacing: 8) {
                    Slider(value: $volume, in: 0...1) {
                        Text("Volume")
                    }
                    .labelsHidden()
                    .frame(width: 150)
                    Text(percentage)
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                .environment(\.layoutDirection, .leftToRight)
            }
            Picker("Adhan voice", selection: $voice) {
                ForEach(AdhanVoice.allCases, id: \.self) { voice in
                    Text(voice.title).tag(voice)
                }
            }
            .onChange(of: voice) { _, _ in
                controller.stopSoundTest()
            }
            LabeledContent("Fajr adhan") {
                AdhanTestButton(recording: AdhanRecording(voice: voice, prayer: .fajr))
            }
            LabeledContent("Adhan for other prayers") {
                AdhanTestButton(recording: AdhanRecording(voice: voice, prayer: .dhuhr))
            }
            LaunchAtLogin.Toggle {
                Text("Launch at login")
            }
        } header: {
            Text("Adhan")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("The adhan plays only while Sakina is open and your Mac is awake.")
                Text("Silent alert shows the prayer in the notch without sound and doesn't pause your music.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var percentage: String {
        let locale = PrayerTimeText(language: CityCatalog.language, region: .current, timeZone: .current).locale
        return volume.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }
}

private struct AdhanTestButton: View {
    let recording: AdhanRecording

    private let controller = AdhanController.shared

    var body: some View {
        let isTesting = controller.isTesting(recording)
        Button {
            if isTesting {
                controller.stopSoundTest()
            } else {
                controller.startSoundTest(recording)
            }
        } label: {
            isTesting ? Text("Stop") : Text("Play")
        }
        .disabled(controller.isAdhanSounding || (controller.isTestingSound && !isTesting))
    }
}

private struct PrayerAlertModePicker: View {
    let prayer: SakinaPrayer
    @Default private var mode: PrayerAlertMode

    init(prayer: SakinaPrayer) {
        self.prayer = prayer
        _mode = Default(.prayerAlertMode(for: prayer))
    }

    var body: some View {
        Picker(prayer.title, selection: $mode) {
            ForEach(PrayerAlertMode.allCases, id: \.self) { option in
                Text(option.title)
                    .foregroundStyle(option == .off && mode == .off ? .secondary : .primary)
                    .tag(option)
            }
        }
    }
}

private extension PrayerAlertMode {
    var title: String {
        switch self {
        case .adhan: String(localized: "prayerAlertMode.adhan", defaultValue: "Adhan")
        case .silent: String(localized: "prayerAlertMode.silent", defaultValue: "Silent alert")
        case .off: String(localized: "prayerAlertMode.off", defaultValue: "Off")
        }
    }
}
