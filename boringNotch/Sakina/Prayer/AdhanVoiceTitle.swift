import Foundation
import SakinaKit

extension AdhanVoice {
    var title: String {
        switch self {
        case .ahmedBukhari: String(localized: "Ahmed Bukhari")
        case .anasSahloul: String(localized: "Anas Sahloul")
        }
    }
}
