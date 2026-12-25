import AppKit
import SakinaKit
import SwiftUI

enum QuranArtwork {
    private static let side = 256
    private static let station = draw("dot.radiowaves.left.and.right")
    private static let surah = draw("book")

    static func data(for item: QuranItem) -> Data? {
        item.isLive ? station : surah
    }

    private static func draw(_ symbol: String) -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let square = NSRect(x: 0, y: 0, width: side, height: side)
        NSGradient(
            starting: NSColor(red: 74 / 255, green: 61 / 255, blue: 24 / 255, alpha: 1),
            ending: NSColor(red: 31 / 255, green: 26 / 255, blue: 12 / 255, alpha: 1)
        )?.draw(in: square, angle: -55)
        let style = NSImage.SymbolConfiguration(pointSize: 96, weight: .light)
            .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(Color.prayerGold)]))
        if let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(style) {
            image.draw(in: NSRect(
                x: square.midX - image.size.width / 2, y: square.midY - image.size.height / 2,
                width: image.size.width, height: image.size.height
            ))
        }
        return bitmap.representation(using: .png, properties: [:])
    }
}
