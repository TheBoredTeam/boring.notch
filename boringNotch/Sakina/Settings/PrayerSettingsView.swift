import Defaults
import SakinaKit
import SwiftUI

struct PrayerSettingsView: View {
    @Default(.useAutomaticLocation) private var useAutomaticLocation
    @Default(.prayerPreferences) private var preferences
    @Default(.hijriDayOffset) private var hijriDayOffset
    @State private var isPickingCity = false

    private let provider = PrayerLocationProvider.shared
    private let adjustablePrayers: [SakinaPrayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    var body: some View {
        Form {
            locationSection
            calculationSection
            AdhanSettingsSection()
            hijriSection
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Prayer")
        .onDisappear {
            AdhanController.shared.stopSoundTest()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            guard notification.object as? NSWindow === SettingsWindowController.shared.window else { return }
            AdhanController.shared.stopSoundTest()
        }
    }

    private var locationSection: some View {
        Section {
            Toggle("Use my location", isOn: $useAutomaticLocation)
            LabeledContent("City") {
                Button {
                    isPickingCity = true
                } label: {
                    HStack(spacing: 4) {
                        Text(cityLabel)
                        Image(systemName: "chevron.up.chevron.down")
                            .imageScale(.small)
                    }
                }
                .popover(isPresented: $isPickingCity, arrowEdge: .bottom) {
                    CityPicker { city in
                        provider.setManualCity(city.location)
                        isPickingCity = false
                    }
                }
            }
        } header: {
            Text("Location")
        } footer: {
            if useAutomaticLocation && provider.needsManualCity {
                locationUnavailableText
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var locationUnavailableText: Text {
        provider.location == nil
            ? Text("Location is unavailable. Choose your city.")
            : Text("Location is unavailable. The chosen city is used instead.")
    }

    private var calculationSection: some View {
        Section {
            Picker("Method", selection: $preferences.chosenPreset) {
                Text("Automatic (\(automaticPreset.title))").tag(nil as PrayerMethodPreset?)
                ForEach(PrayerMethodPreset.allCases, id: \.self) { preset in
                    Text(preset.title).tag(preset as PrayerMethodPreset?)
                }
            }
            Toggle("Hanafi Asr", isOn: $preferences.hanafiAsr)
            VStack(alignment: .leading, spacing: 8) {
                Text("Adjust minutes")
                HStack(alignment: .top) {
                    ForEach(adjustablePrayers, id: \.self) { prayer in
                        offsetControl(for: prayer)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        } header: {
            Text("Calculation")
        }
    }

    private var hijriSection: some View {
        Section {
            Stepper(value: $hijriDayOffset, in: -2...2) {
                LabeledContent("Day adjustment") {
                    Text(signed(hijriDayOffset))
                        .monospacedDigit()
                }
            }
        } header: {
            Text("Hijri")
        }
    }

    private func offsetControl(for prayer: SakinaPrayer) -> some View {
        let value = offset(for: prayer)
        return VStack(spacing: 4) {
            Text(prayer.title)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(signed(value.wrappedValue))
                .monospacedDigit()
            Stepper(prayer.title, value: value, in: -30...30)
                .labelsHidden()
        }
    }

    private var automaticPreset: PrayerMethodPreset {
        .forCountry(provider.location?.countryCode)
    }

    private func offset(for prayer: SakinaPrayer) -> Binding<Int> {
        Binding {
            preferences.offsetsMinutes[prayer] ?? 0
        } set: {
            preferences.offsetsMinutes[prayer] = $0
        }
    }

    private func signed(_ value: Int) -> String {
        let locale = PrayerTimeText(language: CityCatalog.language, region: .current, timeZone: .current).locale
        return value.formatted(.number.sign(strategy: .always(includingZero: false)).locale(locale))
    }

    private var cityLabel: String {
        guard let location = provider.location else {
            return String(localized: "Choose your city")
        }
        let name = CityCatalog.name(for: location)
        guard let code = location.countryCode else { return name }
        return String(localized: "\(name), \(CityCatalog.countryName(for: code))")
    }
}

private struct CityPicker: View {
    let onSelect: (City) -> Void

    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search cities", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(8)
            List(CityCatalog.search(query)) { city in
                Button {
                    onSelect(city)
                } label: {
                    HStack {
                        Text(city.localizedName)
                        Spacer()
                        Text(city.countryName)
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: 300, height: 340)
    }
}

extension PrayerMethodPreset {
    var title: String {
        switch self {
        case .egypt: String(localized: "Egyptian Authority")
        case .saudi: String(localized: "Umm al-Qura (Saudi Arabia)")
        case .kuwait: String(localized: "Kuwait")
        case .qatar: String(localized: "Qatar")
        case .uae: String(localized: "United Arab Emirates")
        case .jordan: String(localized: "Jordan")
        case .algeria: String(localized: "Algeria")
        case .turkey: String(localized: "Diyanet (Turkey)")
        case .muslimWorldLeague: String(localized: "Muslim World League")
        }
    }
}

extension SakinaPrayer {
    var title: String {
        switch self {
        case .fajr: String(localized: "Fajr")
        case .sunrise: String(localized: "Sunrise")
        case .dhuhr: String(localized: "Dhuhr")
        case .asr: String(localized: "Asr")
        case .maghrib: String(localized: "Maghrib")
        case .isha: String(localized: "Isha")
        }
    }
}
