import AppKit

private final class NavigationButton: NSButton {
    let page: Page?
    var active = false { didSet { if active != oldValue { needsDisplay = true } } }
    private var hovering = false { didSet { needsDisplay = true } }

    init(_ page: Page?) {
        self.page = page
        super.init(frame: .zero)
        title = page?.title ?? L10n.text("Inspect File")
        image = symbol(page?.icon ?? "doc.viewfinder", size: 15)
        isBordered = false
        setAccessibilityLabel(title)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .inVisibleRect, .activeInKeyWindow], owner: self))
    }

    required init?(coder: NSCoder) { nil }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func draw(_ dirtyRect: NSRect) {
        if active || hovering || isHighlighted {
            let tint = active ? NSColor.leaf : .labelColor
            tint.withAlphaComponent(isHighlighted ? 0.18 : active ? 0.115 : 0.055).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        }
        let text: NSColor = active ? .leaf : .labelColor
        let ink: NSColor = active ? .leaf : .labelColor.withAlphaComponent(0.72)
        if let image, let icon = image.withSymbolConfiguration(.init(paletteColors: [ink])) {
            let size = icon.size
            icon.draw(
                in: NSRect(
                    x: floor(22 - size.width / 2), y: floor((bounds.height - size.height) / 2),
                    width: size.width, height: size.height), from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: true, hints: nil)
        }
        let font = NSFont.systemFont(ofSize: 14, weight: active ? .semibold : .regular)
        (title as NSString).draw(
            at: .init(x: 41, y: floor(bounds.midY - 8.5)),
            withAttributes: [.font: font, .foregroundColor: text])
        if page == nil {
            ("⌘O" as NSString).draw(
                at: .init(x: bounds.width - 35, y: floor(bounds.midY - 7)),
                withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        }
    }
}

final class Sidebar: NSView {
    private let top = [Page.favorites, .files, .apps, .category(.links)].map { NavigationButton($0) }
    private let categories = Group.allCases.filter { $0 != .links }.map { NavigationButton(.category($0)) }
    private let bottom = [NavigationButton(.history), NavigationButton(nil)]
    private let model: AssociationModel
    private var categoryY: CGFloat = 0
    override var isFlipped: Bool { true }

    init(_ model: AssociationModel) {
        self.model = model
        super.init(frame: .zero)
        for button in top + categories + bottom {
            button.target = self
            button.action = #selector(navigate(_:))
            addSubview(button)
        }
    }
    required init?(coder: NSCoder) { nil }

    @objc private func navigate(_ sender: NavigationButton) {
        guard let page = sender.page else {
            model.openFile()
            return
        }
        model.navigate(to: page)
    }

    func select(_ page: Page?) {
        for button in top + categories + bottom {
            button.active = button.page != nil && page == button.page
        }
    }

    override func layout() {
        super.layout()
        let step = min(40, floor((bounds.height - 135) / 13))
        func arrange(_ buttons: [NavigationButton], y: CGFloat) {
            for (i, button) in buttons.enumerated() {
                button.frame = NSRect(x: 12, y: y + CGFloat(i) * step, width: bounds.width - 24, height: step - 3)
            }
        }
        arrange(top, y: 54)
        categoryY = 54 + step * 4 + 19
        arrange(categories, y: categoryY + 23)
        arrange(bottom, y: bounds.height - 2 * step - 12)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.sidebarBackground.setFill()
        bounds.fill()
        (L10n.text("Categories") as NSString).draw(
            at: .init(x: 25, y: categoryY),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor,
            ])
        NSColor.labelColor.withAlphaComponent(0.09).setFill()
        NSRect(x: 21, y: bottom[0].frame.minY - 9, width: bounds.width - 42, height: 1).fill()
        NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()
    }
}
