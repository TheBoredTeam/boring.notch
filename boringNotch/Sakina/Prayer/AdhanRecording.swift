import Foundation

enum AdhanRecording: String, CaseIterable {
    case standard, ahmedBukhari, anasSahloul

    static let fajrChoices: [AdhanRecording] = [.ahmedBukhari, .anasSahloul]

    var fileName: String {
        switch self {
        case .standard: "adhan"
        case .ahmedBukhari: "adhan-fajr-ahmed-bukhari"
        case .anasSahloul: "adhan-fajr-anas-sahloul"
        }
    }

    var title: String {
        switch self {
        case .standard: String(localized: "prayerAlertMode.adhan", defaultValue: "Adhan")
        case .ahmedBukhari: String(localized: "Ahmed Bukhari")
        case .anasSahloul: String(localized: "Anas Sahloul")
        }
    }
}
