import AppKit

enum Layout {
    static let sidebarWidth: CGFloat = 194
    static let toolbarHeight: CGFloat = 62
    static let footerHeight: CGFloat = 46
    static let selectionWidth: CGFloat = 70
    static let windowSize = NSSize(width: 970, height: 680)
}

extension Group {
    var color: NSColor {
        switch self {
        case .documents: .systemBlue
        case .images: .systemTeal
        case .video: .systemIndigo
        case .audio: .systemPink
        case .code: .systemPurple
        case .archives: .systemOrange
        case .other: .secondaryLabelColor
        case .links: .systemBlue
        }
    }
}

@MainActor enum AppArtwork {
    private static let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 384 * 1024
        return cache
    }()

    static func clear() { cache.removeAllObjects() }

    static func icon(_ url: URL) -> NSImage {
        if let icon = Self.cache.object(forKey: url as NSURL) { return icon }
        return autoreleasepool { thumbnail(url) }
    }

    private static func thumbnail(_ url: URL) -> NSImage {
        let original = NSWorkspace.shared.icon(forFile: url.path)
        let rect = NSRect(x: 0, y: 0, width: 64, height: 64)
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        guard let bitmap, let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return original }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        original.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: rect.size)
        image.addRepresentation(bitmap)
        Self.cache.setObject(image, forKey: url as NSURL, cost: bitmap.bytesPerRow * bitmap.pixelsHigh)
        return image
    }

}

extension NSColor {
    static let sidebarBackground = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.13, green: 0.15, blue: 0.15, alpha: 1)
            : NSColor(srgbRed: 0.956, green: 0.967, blue: 0.966, alpha: 1)
    }
    static let leaf = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.38, green: 0.88, blue: 0.77, alpha: 1)
            : NSColor(srgbRed: 0.01, green: 0.43, blue: 0.35, alpha: 1)
    }
}

@MainActor func symbol(_ name: String, size: CGFloat = 14) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
}

@MainActor func iconAction(_ name: String, _ hint: String, _ target: AnyObject, _ action: Selector) -> NSButton {
    let b = NSButton(image: symbol(name) ?? NSImage(), target: target, action: action)
    b.bezelStyle = .accessoryBarAction
    b.isBordered = false
    b.contentTintColor = .secondaryLabelColor
    b.toolTip = hint
    b.setAccessibilityLabel(hint)
    return b
}

@MainActor func scroller(_ table: NSTableView) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.automaticallyAdjustsContentInsets = false
    scroll.documentView = table
    return scroll
}

@MainActor func label(_ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) -> NSTextField {
    let text = NSTextField(labelWithString: "")
    text.font = .systemFont(ofSize: size, weight: weight)
    text.textColor = color
    text.lineBreakMode = .byTruncatingTail
    text.maximumNumberOfLines = 1
    return text
}
