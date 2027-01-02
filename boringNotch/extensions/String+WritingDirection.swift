//
//  String+WritingDirection.swift
//  boringNotch
//

import SwiftUI

extension String {
    /// The direction of the first letter that has one, or `nil` for text such as "123".
    var writingDirection: LayoutDirection? {
        unicodeScalars.lazy.compactMap(\.writingDirection).first
    }
}

private extension Unicode.Scalar {
    var writingDirection: LayoutDirection? {
        switch properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: break
        default: return nil
        }
        switch value {
        case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF:
            return .rightToLeft
        default:
            return .leftToRight
        }
    }
}
