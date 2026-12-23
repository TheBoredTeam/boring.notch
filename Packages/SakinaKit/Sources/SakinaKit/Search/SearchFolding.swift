import Foundation

public enum SearchFolding {
    public static func fold(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        var scalars = String.UnicodeScalarView()
        for scalar in folded.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar {
            case "\u{0640}", "\u{064B}"..."\u{0655}", "\u{0670}": continue
            case "\u{0671}": scalars.append("\u{0627}")
            case "\u{0649}": scalars.append("\u{064A}")
            case "\u{0629}": scalars.append("\u{0647}")
            case "\u{0131}": scalars.append("i")
            default: scalars.append(scalar)
            }
        }
        return String(scalars)
    }
}
