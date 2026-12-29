import AppKit
import UniformTypeIdentifiers

/// One editable draft for both a single destination and per-type recommendations.
final class ReplacementView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    private let service: any HandlerService
    private let table = NSTableView()
    private let preset = NSPopUpButton()
    private let all = SelectionButton(title: L10n.text("All"))
    private let summary = label(12, .regular, .secondaryLabelColor)
    private let filter = NSButton(title: "", target: nil, action: nil)
    private var selectedPreset = 1
    private var retainedOnly = false
    private var visible = [Int]()
    private var plan: ReplacementPlan?
    private var lookup: Task<ReplacementPlan, Never>?
    var onEdit: ([Change]) -> Void = { _ in }

    override var isFlipped: Bool { true }

    init(source: ApplicationGroup, model: AssociationModel, height: CGFloat) {
        service = model.service
        super.init(frame: NSRect(x: 0, y: 56, width: 570, height: height))
        let icon = NSImageView()
        icon.image = AppArtwork.icon(source.id)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.frame = NSRect(x: 20, y: 10, width: 46, height: 46)
        let title = label(17, .semibold, .labelColor)
        title.stringValue = L10n.text("Replace %@", source.name)
        title.toolTip = source.id.path
        title.frame = NSRect(x: 76, y: 12, width: 250, height: 24)
        summary.frame = NSRect(x: 76, y: 37, width: 250, height: 19)
        summary.stringValue = L10n.text("Loading…")
        preset.frame = NSRect(x: 331, y: 17, width: 220, height: 32)
        preset.setAccessibilityLabel(L10n.text("Replacement App"))
        preset.target = self
        preset.action = #selector(selectPreset)
        preset.isHidden = true
        all.frame = NSRect(x: 22, y: 76, width: 64, height: 22)
        all.target = self
        all.action = #selector(toggleAll)
        all.allowsMixedState = true
        all.isEnabled = false
        filter.frame = NSRect(x: 350, y: 75, width: 194, height: 23)
        filter.isBordered = false
        filter.contentTintColor = .leaf
        filter.font = .systemFont(ofSize: 12)
        filter.alignment = .right
        filter.target = self
        filter.action = #selector(toggleFilter)
        filter.isHidden = true

        table.style = .plain
        table.headerView = nil
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.intercellSpacing = .zero
        table.rowHeight = 53
        table.autoresizingMask = [.width]
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        let column = NSTableColumn(identifier: .init("replacement"))
        column.width = 540
        table.addTableColumn(column)
        table.delegate = self
        table.dataSource = self
        let scroll = scroller(table)
        scroll.frame = NSRect(x: 6, y: 104, width: 558, height: height - 108)
        [icon, title, summary, preset, all, filter, scroll].forEach(addSubview)

        let service = model.service
        let defaults = model.rows
        let work = Task.detached(priority: .userInitiated) {
            ReplacementPlan(source: source, defaults: defaults, service: service)
        }
        lookup = work
        Task { [weak self] in
            let draft = await work.value
            guard let self, !work.isCancelled else { return }
            self.lookup = nil
            self.plan = draft
            self.configurePresets(draft.apps)
            self.refresh()
        }
    }

    required init?(coder: NSCoder) { nil }

    func cancel() { lookup?.cancel() }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 12, y: 69, width: bounds.width - 24, height: bounds.height - 69)
        NSColor.controlBackgroundColor.withAlphaComponent(0.65).setFill()
        NSBezierPath(roundedRect: box, xRadius: 11, yRadius: 11).fill()
        NSColor.separatorColor.withAlphaComponent(0.5).setFill()
        NSRect(x: 20, y: 103, width: bounds.width - 40, height: 0.5).fill()
    }

    private func configurePresets(_ apps: [Recommendation]) {
        preset.removeAllItems()
        preset.addItem(withTitle: L10n.text("Custom"))
        preset.lastItem?.isHidden = true
        preset.addItem(withTitle: L10n.text("Suggest by Type"))
        preset.lastItem?.image = symbol("wand.and.stars", size: 13)
        if !apps.isEmpty { preset.menu?.addItem(.separator()) }
        for app in apps {
            let title = app.name + "   ·   " + L10n.text("%ld items", app.supported.count)
            preset.menu?.addItem(appItem(app, title: title))
        }
        preset.menu?.addItem(.separator())
        preset.addItem(withTitle: L10n.text("Other App…"))
        preset.selectItem(at: 1)
        preset.isHidden = false
    }

    @objc private func selectPreset() {
        guard preset.indexOfSelectedItem > 0 else { return }
        if preset.indexOfSelectedItem == preset.numberOfItems - 1 {
            preset.selectItem(at: selectedPreset)
            chooseOtherApp()
            return
        }
        selectedPreset = preset.indexOfSelectedItem
        plan?.assign(preset.selectedItem?.representedObject as? URL)
        retainedOnly = false
        refresh()
        table.scrollRowToVisible(0)
    }

    private func chooseOtherApp() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK, let url = panel.url else { return }
            guard self.service.installed(url), self.plan?.include(url) == true, let plan = self.plan else {
                let alert = NSAlert()
                alert.messageText = L10n.text("Choose a different app that supports at least one of these types.")
                alert.beginSheetModal(for: window)
                return
            }
            self.configurePresets(plan.apps)
            self.preset.selectItem(at: self.preset.indexOfItem(withRepresentedObject: url))
            self.selectPreset()
        }
    }

    @objc private func toggleFilter() {
        retainedOnly.toggle()
        refresh()
        table.scrollRowToVisible(0)
    }

    @objc private func toggleAll() {
        plan?.toggleAll()
        refresh()
    }

    private func refresh() {
        guard let plan else { return }
        let changes = plan.changes
        let kept = plan.rows.count - changes.count
        let available = plan.rows.filter { $0.destination != nil }.count
        if kept == 0 { retainedOnly = false }
        summary.stringValue = L10n.text("%ld to replace · %ld to keep", changes.count, kept)
        all.isHidden = retainedOnly
        all.isEnabled = available > 0
        all.state = changes.isEmpty ? .off : changes.count == available ? .on : .mixed
        filter.isHidden = kept == 0 || plan.apps.isEmpty
        filter.title = retainedOnly ? L10n.text("Show All") : L10n.text("Keeping %ld ›", kept)
        visible = plan.rows.indices.filter { !retainedOnly || !plan.rows[$0].included }
        table.reloadData()
        onEdit(changes)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard let plan, let id = column?.identifier else { return nil }
        let cell = tableView.makeView(withIdentifier: id, owner: self) as? ReplacementCell ?? ReplacementCell()
        let index = visible[row]
        cell.identifier = id
        cell.configure(plan.rows[index]) { [weak self] app in
            guard let self else { return }
            if let app {
                self.plan?.choose(app, at: index)
                self.selectedPreset = 0
                self.preset.selectItem(at: 0)
            } else {
                self.plan?.toggle(index)
            }
            self.refresh()
        }
        return cell
    }
}

@MainActor private func appItem(_ app: Recommendation, title: String) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let icon = AppArtwork.icon(app.id).copy() as? NSImage
    icon?.size = NSSize(width: 18, height: 18)
    item.image = icon
    item.representedObject = app.id
    item.toolTip = app.id.path
    return item
}

private final class ReplacementCell: NSView {
    private let check = SelectionButton()
    private let icon = NSImageView()
    private let name = label(13, .medium, .labelColor)
    private let detail = label(11.5, .regular, .secondaryLabelColor)
    private let destination = NSPopUpButton()
    private let reason = label(12, .regular, .secondaryLabelColor)
    private var edit: ((URL?) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.target = self
        check.action = #selector(toggle)
        icon.imageScaling = .scaleProportionallyUpOrDown
        destination.target = self
        destination.action = #selector(choose)
        reason.alignment = .right
        [check, icon, name, detail, destination, reason].forEach(addSubview)
    }
    required init?(coder: NSCoder) { nil }

    func configure(_ row: ReplacementPlan.Row, edit: @escaping (URL?) -> Void) {
        self.edit = edit
        let entry = row.entry
        icon.image = TypeIcon.image(entry)
        name.stringValue = entry.title
        detail.stringValue = entry.suffixes + (entry.ambiguous ? "  ·  " + entry.id.raw : "")
        toolTip = entry.title + "  ·  " + entry.suffixes + "  ·  " + entry.id.raw
        check.setAccessibilityLabel(entry.title + " " + entry.suffixes)
        check.isHidden = row.destination == nil
        check.state = row.included ? .on : .off
        destination.setAccessibilityLabel(entry.title + " " + L10n.text("Replacement App"))
        destination.removeAllItems()
        destination.isHidden = row.options.isEmpty
        reason.isHidden = !destination.isHidden
        if row.options.isEmpty {
            reason.stringValue = row.protectedScheme ? L10n.text("App-specific scheme") : L10n.text("No compatible app")
        } else {
            if row.destination == nil { destination.addItem(withTitle: L10n.text("Keep Current App")) }
            for app in row.options {
                destination.menu?.addItem(appItem(app, title: app.name))
                if app.id == row.destination { destination.selectItem(at: destination.numberOfItems - 1) }
            }
        }
        name.textColor = row.included ? .labelColor : .secondaryLabelColor
        icon.alphaValue = row.included ? 1 : 0.55
        destination.alphaValue = row.included ? 1 : 0.7
    }

    override func layout() {
        super.layout()
        check.frame = NSRect(x: 16, y: 15, width: 22, height: 22)
        icon.frame = NSRect(x: 45, y: 9, width: 31, height: 35)
        let width = max(0, bounds.width - 316)
        name.frame = NSRect(x: 86, y: 27, width: width, height: 18)
        detail.frame = NSRect(x: 86, y: 9, width: width, height: 16)
        destination.frame = NSRect(x: bounds.width - 227, y: 11, width: 214, height: 31)
        reason.frame = NSRect(x: bounds.width - 227, y: 17, width: 204, height: 19)
    }

    @objc private func toggle() { edit?(nil) }

    @objc private func choose() {
        if let app = destination.selectedItem?.representedObject as? URL { edit?(app) }
    }
}
