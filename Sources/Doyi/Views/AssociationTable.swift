import AppKit

private enum Column: String {
    case check, title, suffix, app
}

final class AssociationTable: NSTableView, NSTableViewDelegate, NSTableViewDataSource {
    private let model: AssociationModel
    private var source: [Entry] = []
    private var items: [Entry] = []
    private var syncing = false
    private var schemesOnly = false
    private var customExtensions = Set<String>()
    private var customSchemes = Set<String>()

    private func customNames(_ entry: Entry) -> [String] {
        if entry.group == .links {
            return entry.members.map(\.id.raw).filter(customSchemes.contains)
        }
        return entry.tags.filter(customExtensions.contains)
    }
    private let all = SelectionButton(title: L10n.text("All"))

    init(model: AssociationModel) {
        self.model = model
        super.init(frame: NSRect(x: 0, y: 0, width: 730, height: 500))
        style = .plain
        rowHeight = 54
        intercellSpacing = .zero
        allowsMultipleSelection = true
        allowsEmptySelection = true
        allowsColumnReordering = false
        columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        backgroundColor = .clear
        focusRingType = .none
        autoresizingMask = [.width]
        add(.check, "", width: Layout.selectionWidth, min: Layout.selectionWidth)
        add(.title, L10n.text("File Type"), width: 248, min: 145)
        add(.suffix, L10n.text("Extension / Scheme"), width: 168, min: 100)
        add(.app, L10n.text("Default Application"), width: 244, min: 164)
        let header = ColumnHeader(frame: NSRect(x: 0, y: 0, width: 730, height: 36))
        headerView = header
        all.target = self
        all.action = #selector(toggleAll)
        all.allowsMixedState = true
        all.font = .systemFont(ofSize: 11, weight: .medium)
        all.frame = NSRect(x: 15, y: 6, width: 55, height: 24)
        all.toolTip = L10n.text("Select all in this list  ⌘A")
        header.addSubview(all)
        delegate = self
        dataSource = self
        target = self
        doubleAction = #selector(editRows)
    }
    required init?(coder: NSCoder) { nil }

    private func add(_ key: Column, _ title: String, width: CGFloat, min: CGFloat) {
        let col = NSTableColumn(identifier: .init(key.rawValue))
        col.width = width
        col.minWidth = min
        col.title = title
        if key == .check {
            col.maxWidth = width
            col.resizingMask = []
        } else {
            col.sortDescriptorPrototype = NSSortDescriptor(key: key.rawValue, ascending: true)
        }
        addTableColumn(col)
    }

    func update(entries: [Entry], selection: Set<Target>) {
        syncing = true
        defer { syncing = false }
        let showSchemes = model.page == .category(.links) && !model.searching
        let layoutChanged = schemesOnly != showSchemes
        if layoutChanged {
            schemesOnly = showSchemes
            tableColumns[1].title = showSchemes ? L10n.text("Name") : L10n.text("File Type")
            tableColumns[2].title = showSchemes ? L10n.text("Scheme") : L10n.text("Extension / Scheme")
            headerView?.needsDisplay = true
        }
        let extensions = Set(model.extra)
        let schemes = Set(model.schemes)
        if layoutChanged || source != entries || customExtensions != extensions || customSchemes != schemes {
            customExtensions = extensions
            customSchemes = schemes
            let changed = !source.elementsEqual(entries, by: { $0.id == $1.id })
            source = entries
            order()
            reloadData()
            if changed && !items.isEmpty { scrollRowToVisible(0) }
        }
        reflect(selection)
    }

    private func order() {
        guard let descriptor = sortDescriptors.first, let key = descriptor.key else {
            items = source
            return
        }
        func value(_ entry: Entry) -> String {
            switch key {
            case Column.title.rawValue: entry.title
            case Column.suffix.rawValue: entry.suffixes
            default: entry.appName
            }
        }
        items = source.sorted {
            value($0).localizedStandardCompare(value($1))
                == (descriptor.ascending ? .orderedAscending : .orderedDescending)
        }
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        syncing = true
        order()
        reloadData()
        reflect(model.selection)
        syncing = false
    }

    private func reflect(_ ids: Set<Target>) {
        let indexes = IndexSet(items.indices.filter { ids.contains(items[$0].id) })
        if selectedRowIndexes != indexes { selectRowIndexes(indexes, byExtendingSelection: false) }
        updateChecks()
    }

    private func updateChecks() {
        all.isEnabled = !items.isEmpty
        all.state = numberOfSelectedRows == 0 ? .off : numberOfSelectedRows == items.count ? .on : .mixed
        enumerateAvailableRowViews { view, row in
            guard let check = view.view(atColumn: 0) as? CheckCell else { return }
            check.button.state = self.isRowSelected(row) ? .on : .off
        }
    }

    @objc private func toggleAll() {
        model.toggleAll(in: items)
        syncing = true
        reflect(model.selection)
        syncing = false
        window?.makeFirstResponder(self)
    }

    @objc private func toggleRow(_ button: NSButton) {
        let index = row(for: button)
        guard items.indices.contains(index) else { return }
        if isRowSelected(index) {
            deselectRow(index)
        } else {
            selectRowIndexes(IndexSet(integer: index), byExtendingSelection: true)
        }
        window?.makeFirstResponder(self)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let i = row(at: point)
        let col = column(at: point)
        if items.indices.contains(i), col >= 0, event.modifierFlags.intersection([.command, .shift]).isEmpty {
            // Route button events before NSTableView replaces the existing multi-selection.
            if let cell = view(atColumn: col, row: i, makeIfNecessary: false) as? CheckCell {
                cell.button.performClick(nil)
                return
            }
            if let cell = view(atColumn: col, row: i, makeIfNecessary: false) as? HandlerCell {
                cell.button.performClick(nil)
                return
            }
        }
        super.mouseDown(with: event)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !syncing else { return }
        model.selection = Set(selectedRowIndexes.compactMap { items.indices.contains($0) ? items[$0].id : nil })
        updateChecks()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let id = NSUserInterfaceItemIdentifier("associationRow")
        let view = makeView(withIdentifier: id, owner: nil) as? FileRow ?? FileRow()
        view.identifier = id
        return view
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let id = tableColumn?.identifier, let col = Column(rawValue: id.rawValue) else { return nil }
        let item = items[row]
        let existing = makeView(withIdentifier: id, owner: nil)
        let view: NSView
        switch col {
        case .check:
            let check = existing as? CheckCell ?? CheckCell()
            check.button.state = isRowSelected(row) ? .on : .off
            check.button.setAccessibilityLabel(item.title + " " + item.suffixes)
            check.button.target = self
            check.button.action = #selector(toggleRow(_:))
            view = check
        case .title:
            let title = existing as? TitleCell ?? TitleCell()
            title.configure(item, custom: customNames(item))
            view = title
        case .suffix:
            let tags = existing as? SuffixCell ?? SuffixCell()
            tags.configure(item)
            view = tags
        case .app:
            let app = existing as? HandlerCell ?? HandlerCell()
            app.configure(item)
            app.button.target = self
            app.button.action = #selector(chooseApp(_:))
            view = app
        }
        view.identifier = id
        return view
    }

    @objc private func chooseApp(_ sender: NSButton) {
        let index = row(for: sender)
        guard items.indices.contains(index) else { return }
        if isRowSelected(index) && numberOfSelectedRows > 1 {
            editRows()
        } else {
            model.modal = .choose(items[index].members)
        }
    }

    @objc private func editRows() { model.choose(items, ids: model.selection) }

    override func menu(for event: NSEvent) -> NSMenu? {
        let i = row(at: convert(event.locationInWindow, from: nil))
        guard items.indices.contains(i) else { return nil }
        if !isRowSelected(i) { selectRowIndexes(IndexSet(integer: i), byExtendingSelection: false) }
        let menu = NSMenu()
        func action(_ title: String, _ selector: Selector) {
            menu.addItem(withTitle: title, action: selector, keyEquivalent: "").target = self
        }
        action(L10n.text("Change Default App…"), #selector(editRows))
        if numberOfSelectedRows == 1 {
            action(
                model.favorite(items[i]) ? L10n.text("Remove from Favorites") : L10n.text("Add to Favorites"),
                #selector(favorite))
            action(L10n.text("Copy Identifier"), #selector(copyID))
            let names = customNames(items[i])
            if !names.isEmpty { menu.addItem(.separator()) }
            let scheme = items[i].group == .links
            for name in names {
                let label = scheme ? name + ":" : "." + name
                let remove = menu.addItem(
                    withTitle: L10n.text("Remove %@ from Doyi", label), action: #selector(removeCustom(_:)),
                    keyEquivalent: "")
                remove.target = self
                remove.representedObject = (name, scheme)
                remove.toolTip = L10n.text("Only removes the manual entry. Default apps stay the same.")
            }
            if !names.isEmpty, model.changes.experimentalFeatures,
                AssociationRemoval.eligible(items[i], manual: model.extra)
            {
                let entry = items[i]
                let item = menu.addItem(
                    withTitle: L10n.text("Remove and Clear Default (Experimental)…"),
                    action: nil, keyEquivalent: "")
                if let app = entry.app, let name = names.first, !model.changes.isBusy {
                    item.representedObject = AssociationRemoval(ext: name, id: entry.id, app: app)
                    item.action = #selector(clearDefault(_:))
                    item.target = self
                } else {
                    item.isEnabled = false
                    if entry.app == nil { item.toolTip = L10n.text("There is no default app to clear.") }
                }
            }
        }
        return menu
    }

    @objc private func clearDefault(_ sender: NSMenuItem) {
        guard let removal = sender.representedObject as? AssociationRemoval, let window,
            window.attachedSheet == nil, !model.changes.isBusy
        else { return }
        Task { await removal.confirm(in: window, model: model) }
    }

    @objc private func removeCustom(_ sender: NSMenuItem) {
        guard let (name, scheme) = sender.representedObject as? (String, Bool) else { return }
        model.removeCustom(name, scheme: scheme)
    }

    @objc private func favorite() {
        if items.indices.contains(selectedRow) { model.toggle(items[selectedRow]) }
    }

    @objc private func copyID() {
        guard items.indices.contains(selectedRow) else { return }
        NSPasteboard.general.clearContents()
        let ids = items[selectedRow].members.map(\.id.raw)
        NSPasteboard.general.setString(ids.joined(separator: "\n"), forType: .string)
    }
}

private final class ColumnHeader: NSTableHeaderView {
    override func draw(_ dirtyRect: NSRect) {
        guard let tableView else { return }
        NSColor.labelColor.withAlphaComponent(0.025).setFill()
        dirtyRect.fill()
        NSColor.separatorColor.withAlphaComponent(0.25).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
        for (index, column) in tableView.tableColumns.enumerated() where index > 0 {
            let rect = headerRect(ofColumn: index)
            let sort = tableView.sortDescriptors.first
            let arrow = sort?.key == column.identifier.rawValue ? (sort?.ascending == true ? "  ↑" : "  ↓") : ""
            let title = column.title + arrow
            (title as NSString).draw(
                at: NSPoint(x: rect.minX + (index == 3 ? 11 : 0), y: (bounds.height - 15) / 2),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ])
        }
    }
}
