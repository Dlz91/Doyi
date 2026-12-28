import AppKit

/// A small, resolution-independent preview of Doyi's window in each appearance.
final class AppearanceButton: NSButton {
    let theme: Preferences.Theme

    init(theme: Preferences.Theme, target: AnyObject, action: Selector) {
        self.theme = theme
        super.init(frame: .zero)
        cell = AppearanceCell(textCell: "")
        self.target = target
        self.action = action
        title = theme.title
        isBordered = false
        setButtonType(.radio)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let selected = state == .on
        let ink: NSColor = selected ? .leaf : .labelColor
        let text = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: selected ? .semibold : .regular),
                .foregroundColor: ink,
            ])
        text.draw(at: NSPoint(x: (bounds.width - text.size().width) / 2, y: 2))

        let rect = NSRect(x: 5, y: 27, width: bounds.width - 10, height: bounds.height - 32)
        let border = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        NSGraphicsContext.saveGraphicsState()
        border.addClip()
        if theme != .dark {
            preview(rect, dark: false)
        }
        if theme == .system { NSRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height).clip() }
        if theme != .light { preview(rect, dark: true) }
        if isHighlighted {
            NSColor.black.withAlphaComponent(0.1).setFill()
            rect.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.labelColor.withAlphaComponent(0.1).setStroke()
        border.stroke()
        if selected {
            ink.setStroke()
            let ring = NSBezierPath(roundedRect: rect.insetBy(dx: -3, dy: -3), xRadius: 10, yRadius: 10)
            ring.lineWidth = 2
            ring.stroke()
        }
    }

    private func preview(_ rect: NSRect, dark: Bool) {
        func color(_ hex: Int) -> NSColor {
            NSColor(
                srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        func fill(_ r: NSRect, _ hex: Int, radius: CGFloat = 0) {
            color(hex).setFill()
            NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
        }
        let sky = dark ? 0x263951 : 0xB2DFD6
        NSGradient(starting: color(dark ? 0x61869A : 0xFFF0D6), ending: color(sky))?.draw(in: rect, angle: 90)
        fill(NSRect(x: rect.maxX - 25, y: rect.maxY - 19, width: 12, height: 12), dark ? 0xFFF2D4 : 0xFFA76F, radius: 6)
        for (offset, shade) in [(36, dark ? 0x296967 : 0x7EC8AD), (-45, dark ? 0x194A50 : 0x389886)] {
            color(shade).setFill()
            NSBezierPath(ovalIn: rect.offsetBy(dx: CGFloat(offset), dy: -32).insetBy(dx: -16, dy: -2)).fill()
        }
        let pane = rect.insetBy(dx: 19, dy: 11).offsetBy(dx: -4, dy: -3)
        fill(pane.offsetBy(dx: 0, dy: -2), dark ? 0x132F39 : 0x599B89, radius: 5)
        fill(pane, dark ? 0x34373C : 0xEFF4F4, radius: 5)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: pane, xRadius: 5, yRadius: 5).addClip()
        let x = pane.minX + 23
        fill(NSRect(x: x, y: pane.minY, width: pane.width - 23, height: pane.height), dark ? 0x202226 : 0xFFFFFF)
        for (i, tint) in [0xFA7569, 0xF9BE4F, 0x72C891].enumerated() {
            fill(NSRect(x: pane.minX + 4 + CGFloat(i) * 5, y: pane.maxY - 7, width: 3, height: 3), tint, radius: 1.5)
        }
        fill(NSRect(x: pane.minX + 3, y: pane.maxY - 19, width: 17, height: 6), dark ? 0x426963 : 0xB6DFD5, radius: 2)
        for i in 0..<3 {
            let y = pane.maxY - 12 - CGFloat(i) * 10
            fill(NSRect(x: x + 6, y: y, width: 5, height: 5), dark ? 0x79C6B7 : 0x55AE99, radius: 1.5)
            fill(
                NSRect(x: x + 15, y: y + 1, width: i == 1 ? 19 : 26, height: 3), dark ? 0x636970 : 0xD6DEDE, radius: 1.5
            )
        }
    }
}

// The standard radio cell only tracks its indicator and title. The preview fills the control.
private final class AppearanceCell: NSButtonCell {
    override func hitTest(for event: NSEvent, in cellFrame: NSRect, of controlView: NSView) -> NSCell.HitResult {
        let point = controlView.convert(event.locationInWindow, from: nil)
        guard cellFrame.contains(point) else { return [] }
        return isEnabled ? [.contentArea, .trackableArea] : [.contentArea]
    }
}
