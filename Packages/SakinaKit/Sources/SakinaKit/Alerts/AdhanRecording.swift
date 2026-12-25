public enum AdhanVoice: String, CaseIterable, Sendable {
    case ahmedBukhari, anasSahloul

    fileprivate var fileName: String {
        switch self {
        case .ahmedBukhari: "ahmed-bukhari"
        case .anasSahloul: "anas-sahloul"
        }
    }
}

public struct AdhanRecording: Hashable, Sendable {
    public let voice: AdhanVoice
    public let isFajr: Bool

    public init(voice: AdhanVoice, prayer: SakinaPrayer) {
        self.voice = voice
        isFajr = prayer == .fajr
    }

    public var fileName: String {
        (isFajr ? "adhan-fajr-" : "adhan-") + voice.fileName
    }
}
