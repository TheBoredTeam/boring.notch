import AppKit
import CoreText
import Foundation
import SwiftUI

enum DhikrFont {
    static let name = "IBMPlexSansArabic-Regular"

    private nonisolated(unsafe) static let descriptor: CTFontDescriptor? = {
        guard let url = Bundle.module.url(forResource: name, withExtension: "ttf") else { return nil }
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
        return descriptors?.first { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String == name }
    }()

    static func font(size: CGFloat) -> CTFont? {
        descriptor.map { CTFontCreateWithFontDescriptor($0, size, nil) }
    }
}

extension Font {
    public static func dhikr(size: CGFloat) -> Font {
        DhikrFont.font(size: size).map { Font($0) } ?? .system(size: size)
    }
}

extension NSFont {
    public static func dhikr(size: CGFloat) -> NSFont {
        DhikrFont.font(size: size) ?? .systemFont(ofSize: size)
    }
}
