import AppKit

// Shared, virtualized one-column list for apps, history and review sheets.
struct ListItem {
    let title: String
    var detail = ""
    var trailing = ""
    var app: URL?
    var checked: Bool?
    var enabled = true
    var action: (@MainActor () -> Void)?
}

final class ItemList: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    var items: [ListItem] = [] {
        didSet { table.reloadData() }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        hasVerticalScroller = true
        autohidesScrollers = true
        automaticallyAdjustsContentInsets = false
        drawsBackground = false
        table.style = .plain
        table.headerView = nil
        table.backgroundColor = .clear
        table.autoresizingMask = [.width]
        table.intercellSpacing = .zero
        table.rowHeight = 56
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("item"))
        column.width = 480
        table.addTableColumn(column)
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.action = #selector(clicked)
        table.selectionHighlightStyle = .none
        documentView = table
    }
    required init?(coder: NSCoder) { nil }

    func scrollToStart() { if !items.isEmpty { table.scrollRowToVisible(0) } }
    @objc private func clicked() {
        let i = table.clickedRow
        if items.indices.contains(i), items[i].enabled { items[i].action?() }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("row")
        let view = table.makeView(withIdentifier: id, owner: nil) as? ItemCell ?? ItemCell()
        view.identifier = id
        view.configure(items[row])
        return view
    }

    func showLibrary(_ model: AssociationModel, history: Bool) {
        if !history {
            items = model.groups.map { group in
                let url = group.id
                let details = group.entries.prefix(6).map { $0.tags.first.map { "." + $0 } ?? $0.id.raw + ":" }
                return ListItem(
                    title: group.name, detail: details.joined(separator: "   "),
                    trailing: L10n.text("%ld types   ›", group.entries.count), app: url
                ) {
                    model.selectedApp = url
                }
            }
            return
        }
        var rows = [ListItem]()
        for batch in model.history {
            let undo = batch.changes.compactMap(\.reverse)
            rows.append(
                ListItem(
                    title: batch.time.formatted(date: .abbreviated, time: .standard),
                    trailing: undo.count > 1 ? L10n.text("Undo %ld…", undo.count) : "",
                    enabled: undo.count > 1
                ) { model.modal = .undo(undo) })
            for change in batch.changes {
                let old = change.before.map(displayName) ?? L10n.text("None")
                rows.append(
                    ListItem(
                        title: change.title + "   " + change.tags, detail: old + "  →  " + displayName(change.after),
                        trailing: change.reverse == nil ? L10n.text("No previous app") : L10n.text("Undo…"),
                        app: change.after, enabled: change.reverse != nil
                    ) {
                        if let reverse = change.reverse { model.modal = .undo([reverse]) }
                    })
            }
        }
        items = rows
    }
}

private final class ItemCell: NSView {
    private let name = label(13, .medium, .labelColor)
    private let details = label(11.5, .regular, .secondaryLabelColor)
    private let trailing = label(12, .regular, .leaf)
    private let artwork = NSImageView()
    private let check = NSImageView()
    private let control = NSButton()
    private var action: (@MainActor () -> Void)?
    private var hovering = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        artwork.imageScaling = .scaleProportionallyUpOrDown
        trailing.alignment = .right
        control.isBordered = false
        control.title = ""
        control.target = self
        control.action = #selector(choose)
        [name, details, trailing, artwork, check, control].forEach(addSubview)
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .inVisibleRect, .activeInKeyWindow], owner: self))
    }
    required init?(coder: NSCoder) { nil }
    @objc private func choose() { action?() }
    func configure(_ item: ListItem) {
        name.stringValue = item.title
        details.stringValue = item.detail
        trailing.stringValue = item.trailing
        trailing.textColor = item.enabled ? .leaf : .secondaryLabelColor
        artwork.image = item.app.map(AppArtwork.icon)
        check.image = item.checked.flatMap { symbol($0 ? "checkmark.square.fill" : "square", size: 16) }
        check.contentTintColor = item.checked == true ? .leaf : .secondaryLabelColor
        action = item.enabled ? item.action : nil
        control.isEnabled = action != nil
        control.toolTip = [item.title, item.detail, item.app?.path ?? "", item.trailing].filter { !$0.isEmpty }.joined(
            separator: "\n")
        control.setAccessibilityLabel(item.title + " " + item.detail + " " + item.trailing)
        control.setAccessibilityValue(item.checked)
        needsLayout = true
    }
    override func layout() {
        super.layout()
        control.frame = bounds
        check.frame = NSRect(x: 17, y: 18, width: 20, height: 20)
        let start: CGFloat = check.image == nil ? 18 : 48
        let x = artwork.image == nil ? start : start + 44
        let right = min(max(0, bounds.width * 0.32), trailing.intrinsicContentSize.width + 4)
        artwork.frame = NSRect(x: start, y: 10, width: 36, height: 36)
        let width = max(1, bounds.width - x - right - 28)
        name.frame = NSRect(x: x, y: details.stringValue.isEmpty ? 19 : 28, width: width, height: 18)
        details.frame = NSRect(x: x, y: 9, width: width, height: 17)
        trailing.frame = NSRect(x: bounds.width - right - 18, y: 19, width: right, height: 18)
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func prepareForReuse() {
        super.prepareForReuse()
        hovering = false
    }
    override func draw(_ dirtyRect: NSRect) {
        if hovering && action != nil {
            NSColor.leaf.withAlphaComponent(0.08).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 1), xRadius: 9, yRadius: 9).fill()
        }
    }
}

@MainActor func presentAdd(in window: NSWindow, model: AssociationModel, query: String) {
    let alert = NSAlert()
    alert.messageText = L10n.text("Add Type")
    alert.informativeText = L10n.text("Inspect a default app without changing it.")
    let choice = NSSegmentedControl(
        labels: [L10n.text("Extension"), L10n.text("URL Scheme")],
        trackingMode: .selectOne, target: nil, action: nil)
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let preferScheme = model.page == .category(.links) && !term.isEmpty && TypeCatalog.extensionPrefix(term) == nil
    let isScheme = preferScheme || term.hasSuffix(":") || term.hasSuffix("://")
    choice.selectedSegment = isScheme ? 1 : 0
    let field = NSTextField()
    field.stringValue = TypeCatalog.normalize(term, scheme: isScheme) ?? ""
    field.placeholderString = L10n.text("e.g. .md or mailto")
    let box = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 70))
    choice.frame = NSRect(x: 0, y: 38, width: 300, height: 28)
    field.frame = NSRect(x: 0, y: 4, width: 300, height: 26)
    box.addSubview(choice)
    box.addSubview(field)
    alert.accessoryView = box
    alert.addButton(withTitle: L10n.text("Show"))
    alert.addButton(withTitle: L10n.text("Cancel"))
    alert.window.initialFirstResponder = field
    alert.beginSheetModal(for: window) { response in
        model.modal = nil
        guard response == .alertFirstButtonReturn else { return }
        let scheme = choice.selectedSegment == 1
        if let value = TypeCatalog.normalize(field.stringValue, scheme: scheme) {
            model.add(value, scheme: scheme)
        } else {
            model.error = L10n.text("Enter a valid extension or scheme.")
        }
    }
}
