import AppKit

final class FileRow: NSTableRowView {
    override var isEmphasized: Bool {
        get { false }
        set {}
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        NSColor.leaf.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 7, dy: 1), xRadius: 9, yRadius: 9).fill()
    }

    override func drawSeparator(in dirtyRect: NSRect) {
        NSColor.separatorColor.withAlphaComponent(0.25).setFill()
        NSRect(
            x: Layout.selectionWidth, y: bounds.maxY - 1, width: bounds.width - Layout.selectionWidth - 18, height: 0.5
        ).fill()
    }
}

// Native NSButton tracking and accessibility, with a single drawing pass per control.
final class SelectionButton: NSButton {
    init(title: String = "") {
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        setButtonType(.toggle)
        setAccessibilityRole(.checkBox)
    }
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 1.5, y: floor(bounds.midY) - 7.5, width: 15, height: 15)
        let border = NSBezierPath(roundedRect: box, xRadius: 4.5, yRadius: 4.5)
        if state == .off {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.12 : 0.035).setFill()
            border.fill()
            NSColor.labelColor.withAlphaComponent(0.21).setStroke()
            border.stroke()
        } else {
            NSColor.leaf.setFill()
            border.fill()
            let mark = NSBezierPath()
            mark.lineCapStyle = .round
            mark.lineJoinStyle = .round
            mark.lineWidth = 1.8
            mark.move(to: .init(x: 5, y: box.midY))
            if state == .on { mark.line(to: .init(x: 8, y: box.midY + 3)) }
            mark.line(to: .init(x: 13, y: box.midY - (state == .on ? 3 : 0)))
            NSColor.textBackgroundColor.setStroke()
            mark.stroke()
        }
        if !title.isEmpty {
            (title as NSString).draw(
                at: .init(x: 22, y: box.midY - 7),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ])
        }
    }
}

final class CheckCell: NSView {
    let button = SelectionButton()
    override init(frame: NSRect) {
        super.init(frame: frame)
        addSubview(button)
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        button.frame = NSRect(x: 15, y: bounds.midY - 11, width: 22, height: 22)
    }
}

@MainActor private let singleLineStyle: NSParagraphStyle = {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    return style
}()

@MainActor private func drawLabel(
    _ text: String, _ rect: NSRect, size: CGFloat,
    weight: NSFont.Weight = .regular, color: NSColor = .labelColor
) {
    (text as NSString).draw(
        in: rect,
        withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
            .paragraphStyle: singleLineStyle,
        ])
}

final class TitleCell: NSView {
    private var artwork: NSImage?
    private var name = ""
    private var detail = ""
    private var badge = ""
    override var isFlipped: Bool { true }

    func configure(_ item: Entry, custom: [String]) {
        artwork = TypeIcon.image(item)
        name = item.title
        if !item.ambiguous, !item.dotfileNames.isEmpty {
            detail = item.tags.count == 1 ? L10n.text("Matches *.%@ only", item.tags[0]) : L10n.text("Extensions only")
        } else {
            detail = item.ambiguous ? item.id.raw : ""
        }
        badge = custom.isEmpty ? "" : L10n.text("Custom")
        var hint = item.title + "  ·  " + (item.group == .links ? item.suffixes : item.id.raw)
        if !custom.isEmpty {
            let names = custom.map { item.group == .links ? $0 + ":" : "." + $0 }
            hint += "\n" + L10n.text("Manually added · %@", names.joined(separator: ", "))
        }
        toolTip = hint
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(toolTip)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let y = bounds.midY
        artwork?.draw(
            in: NSRect(x: 0, y: y - 18, width: 32, height: 36), from: .zero,
            operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        let x: CGFloat = 43
        let width = max(0, bounds.width - x - 8)
        let top = y - (detail.isEmpty ? 9 : 17)
        var titleWidth = width
        if !badge.isEmpty {
            let font = NSFont.systemFont(ofSize: 10, weight: .medium)
            let size = (badge as NSString).size(withAttributes: [.font: font])
            let badgeWidth = ceil(size.width) + 12
            let natural = (name as NSString).size(withAttributes: [
                .font: NSFont.systemFont(ofSize: 13.3, weight: .medium)
            ])
            titleWidth = max(0, min(ceil(natural.width) + 1, width - badgeWidth - 6))
            let rect = NSRect(x: x + titleWidth + 6, y: top + 1, width: badgeWidth, height: 16)
            NSColor.leaf.withAlphaComponent(0.11).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
            (badge as NSString).draw(
                at: NSPoint(x: rect.minX + 6, y: rect.midY - size.height / 2),
                withAttributes: [.font: font, .foregroundColor: NSColor.leaf])
        }
        drawLabel(name, NSRect(x: x, y: top, width: titleWidth, height: 19), size: 13.3, weight: .medium)
        if !detail.isEmpty {
            drawLabel(detail, NSRect(x: x, y: y + 1, width: width, height: 15), size: 10.8, color: .secondaryLabelColor)
        }
    }
}

// Draw the badge separately so the symbol never shares a fill layer with its background.
final class SuffixCell: NSView {
    private var tags: [String] = []
    func configure(_ item: Entry) {
        tags = item.labels
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(item.suffixes)
        toolTip = item.suffixes
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: singleLineStyle,
        ]
        var x: CGFloat = 0
        for (i, tag) in tags.enumerated() {
            let remaining = bounds.width - 8 - x
            if remaining <= 0 { break }
            var text = tag as NSString
            let more = i > 0 && text.size(withAttributes: attrs).width + 12 > remaining - (i == tags.count - 1 ? 0 : 32)
            if more { text = "+\(tags.count - i)" as NSString }
            let size = text.size(withAttributes: attrs)
            let reserve: CGFloat = i == 0 && tags.count > 1 && tag.hasSuffix(":") ? 34 : 0
            let width = min(remaining - reserve, size.width.rounded(.up) + 12)
            NSColor.labelColor.withAlphaComponent(0.05).setFill()
            NSBezierPath(
                roundedRect: NSRect(x: x, y: bounds.midY - 10, width: width, height: 20),
                xRadius: 5, yRadius: 5
            ).fill()
            text.draw(
                in: NSRect(x: x + 6, y: bounds.midY - size.height / 2, width: max(0, width - 10), height: size.height),
                withAttributes: attrs)
            if more { break }
            x += width + 5
        }
    }
}

final class HandlerCell: NSView {
    let button = NSButton()
    private var icon: NSImage?
    private var name = ""
    private var missing = false
    override var isFlipped: Bool { true }
    private var hovering = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        button.title = ""
        button.isBordered = false
        button.bezelStyle = .regularSquare
        addSubview(button)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func prepareForReuse() {
        super.prepareForReuse()
        hovering = false
    }

    func configure(_ item: Entry) {
        icon = item.app.map(AppArtwork.icon) ?? symbol("app.dashed")
        name = item.appName
        missing = item.app == nil
        needsDisplay = true
        button.toolTip = item.app?.path ?? L10n.text("Choose Application")
        button.setAccessibilityLabel(item.title + " · " + item.appName)
    }

    override func layout() {
        super.layout()
        button.frame = NSRect(x: 0, y: bounds.midY - 17, width: max(0, bounds.width - 18), height: 34)
    }

    override func draw(_ dirtyRect: NSRect) {
        let border = NSBezierPath(roundedRect: button.frame.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
        NSColor.labelColor.withAlphaComponent(hovering ? 0.075 : 0.027).setFill()
        border.fill()
        NSColor.labelColor.withAlphaComponent(hovering ? 0.16 : 0.065).setStroke()
        border.stroke()

        let y = bounds.midY
        icon?.draw(
            in: NSRect(x: 8, y: y - 13, width: 26, height: 26), from: .zero,
            operation: .sourceOver, fraction: missing ? 0.4 : 1, respectFlipped: true, hints: nil)
        drawLabel(
            name, NSRect(x: 42, y: y - 9, width: max(0, button.frame.width - 70), height: 18),
            size: 13, color: missing ? .secondaryLabelColor : .labelColor)
        let x = button.frame.maxX - 17
        let arrows = NSBezierPath()
        for d: CGFloat in [-1, 1] {
            arrows.move(to: .init(x: x - 3, y: y + d * 2))
            arrows.line(to: .init(x: x, y: y + d * 5))
            arrows.line(to: .init(x: x + 3, y: y + d * 2))
        }
        NSColor.secondaryLabelColor.setStroke()
        arrows.lineWidth = 1.3
        arrows.lineCapStyle = .round
        arrows.lineJoinStyle = .round
        arrows.stroke()
    }
}
