public enum TextDirection: Sendable {
    case leftToRight, rightToLeft

    public static func firstStrong(in text: String) -> TextDirection? {
        text.unicodeScalars.lazy.compactMap(direction).first
    }

    private static func direction(of scalar: Unicode.Scalar) -> TextDirection? {
        switch scalar {
        case "\u{200E}": return .leftToRight
        case "\u{200F}", "\u{061C}": return .rightToLeft
        default: break
        }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter:
            return isRightToLeftLetter(scalar) ? .rightToLeft : .leftToRight
        default:
            return nil
        }
    }

    private static func isRightToLeftLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: true
        default: false
        }
    }
}
