import Foundation

extension String {
    public var trimmedOrNil: String? {
        let hasContent = unicodeScalars.contains {
            !$0.properties.isWhitespace && $0.properties.generalCategory != .format
        }
        return hasContent ? trimmingCharacters(in: .whitespacesAndNewlines) : nil
    }
}
