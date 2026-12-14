import AppKit

/// A device's menu bar icon, with a bolt in its lower right corner while it's on power.
@MainActor
enum MenuBarIcon {
    private static var cache: [String: NSImage] = [:]

    static func image(for kind: DeviceKind, powered: Bool) -> NSImage {
        let key = "\(kind.symbolName)-\(powered)"
        if let image = cache[key] { return image }
        let image = powered ? badged(symbol(kind)) : symbol(kind)
        image.isTemplate = true
        image.accessibilityDescription = powered ? "Charging" : nil
        cache[key] = image
        return image
    }

    private static func symbol(_ kind: DeviceKind) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let image = NSImage(systemSymbolName: kind.symbolName, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: DeviceKind.other.symbolName, accessibilityDescription: nil)!
        return image.withSymbolConfiguration(config) ?? image
    }

    /// The icon with a bolt over its lower right corner, and a clear gap around the bolt so it reads
    /// apart from the glyph under it.
    private static func badged(_ base: NSImage) -> NSImage {
        let bolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)!
        let boltSmall = bolt.withSymbolConfiguration(.init(pointSize: 9, weight: .bold)) ?? bolt
        let boltHalo = bolt.withSymbolConfiguration(.init(pointSize: 9, weight: .black)) ?? bolt
        let overhang: CGFloat = 4
        let size = NSSize(width: base.size.width + overhang, height: base.size.height)
        return render(size) {
            base.draw(in: NSRect(origin: .zero, size: base.size))
            let boltRect = NSRect(x: size.width - boltSmall.size.width, y: 0, width: boltSmall.size.width, height: boltSmall.size.height)
            // The halo: the bolt drawn larger, clearing what's under it.
            boltHalo.draw(in: boltRect.insetBy(dx: -1.5, dy: -1.5), from: .zero, operation: .destinationOut, fraction: 1)
            boltSmall.draw(in: boltRect)
        }
    }

    /// Draws into a bitmap of its own, so clearing the halo can't reach anything behind the icon.
    private static func render(_ size: NSSize, _ draw: () -> Void) -> NSImage {
        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }
}
