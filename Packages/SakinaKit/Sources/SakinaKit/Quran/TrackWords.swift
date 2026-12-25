import Foundation

enum TrackWords {
    private static let joints: Set<String> = ["and", "feat", "ft", "featuring", "with"]

    static func parts(of text: String) -> [[String]] {
        let latin = text.precomposedStringWithCanonicalMapping.lowercased().replacingOccurrences(of: "ş", with: "sh")
        let scalars = Array(SearchFolding.fold(latin).unicodeScalars)
        var parts: [[String]] = [[]]
        var word = String.UnicodeScalarView()

        func endWord() {
            let ended = String(word)
            word.removeAll()
            if joints.contains(ended) {
                parts.append([])
            } else if !ended.isEmpty {
                parts[parts.count - 1].append(ended)
            }
        }

        for (index, scalar) in scalars.enumerated() {
            switch kind(of: scalar) {
            case .skipped:
                continue
            case .digit(let digit):
                if let last = word.last, !isDigit(last) { endWord() }
                word.append(contentsOf: String(digit).unicodeScalars)
            case .letter:
                if let last = word.last, isDigit(last) || isArabic(last) != isArabic(scalar) { endWord() }
                word.append(scalar)
            case .space:
                endWord()
            case .dash:
                endWord()
                let around = scalars[max(index - 1, 0)...min(index + 1, scalars.count - 1)]
                if around.contains(where: \.properties.isWhitespace) { parts.append([]) }
            case .separator:
                endWord()
                parts.append([])
            }
        }
        endWord()
        return parts.filter { !$0.isEmpty }
    }

    private enum Kind {
        case letter, digit(Int), space, dash, separator, skipped
    }

    private static func kind(of scalar: Unicode.Scalar) -> Kind {
        switch scalar {
        case "'", "’", "‘", "`", "´", "\u{0621}": return .skipped
        case ",", "،", ";", "؛", "&", "/", "\\", "|", "+", "(", ")", "[", "]", "{", "}", "•", "·", ":", "\n":
            return .separator
        default: break
        }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .otherLetter: return .letter
        case .decimalNumber: return .digit(Int(scalar.properties.numericValue ?? 0))
        case .nonspacingMark, .modifierLetter, .modifierSymbol, .format: return .skipped
        case .dashPunctuation: return .dash
        default: return .space
        }
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar)
    }

    private static func isArabic(_ scalar: Unicode.Scalar) -> Bool {
        ("\u{0600}"..."\u{06FF}").contains(scalar)
    }
}
