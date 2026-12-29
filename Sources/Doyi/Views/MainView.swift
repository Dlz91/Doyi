import AppKit
import Observation

final class MainView: NSView, NSSearchFieldDelegate {
    let model: AssociationModel
    private let sidebar: Sidebar
    private let files: AssociationTable
    private let scroll: NSScrollView
    private let heading = label(19, .semibold, .labelColor)
    private let status = label(12, .regular, .secondaryLabelColor)
    private let hint = label(12, .regular, .secondaryLabelColor)
    private let empty = label(14, .medium, .secondaryLabelColor)
    private let search = NSSearchField()
    private var other: ItemList?
    private var sheet: ChangeSheet?
    private var dragging = false
    private lazy var collapse = iconAction("sidebar.left", L10n.text("Toggle Sidebar"), self, #selector(switchSidebar))
    private lazy var back = iconAction("chevron.left", L10n.text("Back"), self, #selector(goBack))
    private lazy var reload = iconAction("arrow.clockwise", L10n.text("Refresh  ⌘R"), self, #selector(refresh))
    private lazy var plus = iconAction("plus", L10n.text("Add Type  ⌘N"), self, #selector(add))
    private lazy var addFromSearch = NSButton(title: L10n.text("Add Type…"), target: self, action: #selector(add))
    private lazy var replace = iconAction(
        "arrow.left.arrow.right", L10n.text("Replace App…"), self, #selector(replaceApp))
    private lazy var star = iconAction("star", L10n.text("Toggle Favorite"), self, #selector(toggleStar))
    private lazy var clear = NSButton(title: L10n.text("Clear"), target: self, action: #selector(clearSelection))
    private lazy var change = NSButton(title: L10n.text("Change All…"), target: self, action: #selector(edit))
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    init(frame: NSRect, model: AssociationModel) {
        self.model = model
        sidebar = Sidebar(model)
        files = AssociationTable(model: model)
        scroll = scroller(files)
        super.init(frame: frame)
        search.delegate = self
        search.placeholderString = L10n.text("Search types or apps")
        search.setAccessibilityLabel(search.placeholderString)
        search.controlSize = .large
        heading.lineBreakMode = .byTruncatingMiddle
        hint.stringValue = L10n.text("Drop a file to inspect")
        hint.alignment = .right
        empty.alignment = .center
        addFromSearch.image = symbol("plus", size: 12)
        addFromSearch.imagePosition = .imageLeading
        addFromSearch.bezelColor = .leaf
        addFromSearch.isHidden = true
        addFromSearch.sizeToFit()
        replace.isHidden = true
        clear.isBordered = false
        clear.keyEquivalent = "\u{1b}"
        change.keyEquivalent = "\r"
        change.bezelColor = .leaf
        [
            sidebar, scroll, heading, search, collapse, replace, reload, plus, back, status, hint, empty, addFromSearch,
            star, clear, change,
        ]
        .forEach(addSubview)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { nil }

    func start() {
        window?.makeFirstResponder(files)
        model.loadInitial()
        watch()
    }

    func relocalize(in window: NSWindow) {
        let content = MainView(frame: bounds, model: model)
        content.sidebar.isHidden = sidebar.isHidden
        content.files.sortDescriptors = files.sortDescriptors
        window.contentView = content
        model.refreshActiveView()
        content.watch()
        window.makeFirstResponder(content.files)
    }

    func becameActive() {
        if model.modal == nil && !model.loading && !model.rows.isEmpty { model.refreshActiveView() }
    }

    private func watch() {
        withObservationTracking {
            render()
        } onChange: { [weak self] in
            Task { @MainActor in self?.watch() }
        }
    }

    private func render() {
        let searchMode = model.searching
        let rows = model.visible
        let offerAdd = searchMode && !model.loading && rows.isEmpty
        addFromSearch.isHidden = !offerAdd
        if let modal = model.modal, let window, window.attachedSheet == nil {
            switch modal {
            case .add: presentAdd(in: window, model: model, query: offerAdd ? model.query : "")
            default:
                let dialog = ChangeSheet(model: model, modal: modal)
                sheet = dialog
                window.beginSheet(dialog) { [weak self] _ in
                    self?.sheet = nil
                    self?.model.modal = nil
                }
            }
        }
        if let message = model.error, let window, window.attachedSheet == nil {
            let alert = NSAlert()
            alert.messageText = message
            alert.beginSheetModal(for: window) { [weak self] _ in self?.model.error = nil }
        }
        if search.stringValue != model.query { search.stringValue = model.query }
        let page = model.page
        let app = model.selectedApp
        let library = !searchMode && ((page == .apps && app == nil) || page == .history)
        let count = model.selection.count
        sidebar.select(page)
        heading.stringValue = searchMode ? L10n.text("Search Results") : app.map(displayName) ?? page.title
        back.isHidden = app == nil || searchMode
        replace.isHidden = back.isHidden || rows.isEmpty
        replace.isEnabled = !model.loading
        reload.isEnabled = !model.loading
        scroll.isHidden = library
        hint.isHidden = library || count > 0
        clear.isHidden = library || count == 0
        change.isHidden = clear.isHidden
        star.isHidden = library || count != 1
        if library {
            let list = other ?? ItemList()
            if other == nil {
                other = list
                addSubview(list)
            }
            list.showLibrary(model, history: page == .history)
            empty.isHidden = !list.items.isEmpty
            empty.stringValue =
                model.loading
                ? L10n.text("Loading…")
                : (page == .history ? L10n.text("No Changes Yet") : L10n.text("No Applications"))
            status.stringValue = ""
        } else {
            other?.removeFromSuperview()
            other = nil
            files.update(entries: rows, selection: model.selection)
            empty.isHidden = !rows.isEmpty
            if rows.isEmpty {
                empty.stringValue =
                    model.loading
                    ? L10n.text("Loading…")
                    : (searchMode ? model.noMatchesMessage : L10n.text("No types. Use + to add one."))
            }
            var batch = count > 1
            if page == .category(.links) && !searchMode {
                let displayed = count == 0 ? rows : rows.filter { model.selection.contains($0.id) }
                let protocols = displayed.reduce(0) { $0 + max(1, $1.variants.count) }
                status.stringValue =
                    count == 0
                    ? L10n.text("%ld groups · %ld schemes", displayed.count, protocols)
                    : L10n.text("Selected %ld groups · %ld schemes", displayed.count, protocols)
                batch = protocols > 1
            } else {
                status.stringValue =
                    count == 0
                    ? L10n.text("%ld items", rows.count) : L10n.text("%ld of %ld selected", count, rows.count)
            }
            if count == 1, let row = rows.first(where: { model.selection.contains($0.id) }) {
                let favorite = model.favorite(row)
                star.image = symbol(favorite ? "star.fill" : "star")
                star.contentTintColor = favorite ? .systemOrange : .secondaryLabelColor
            }
            change.title = batch ? L10n.text("Change All…") : L10n.text("Change Default…")
        }
        needsLayout = true
        needsDisplay = true
    }

    private var left: CGFloat { sidebar.isHidden ? 0 : Layout.sidebarWidth }

    override func layout() {
        super.layout()
        let w = bounds.width
        let h = bounds.height
        sidebar.frame = NSRect(x: 0, y: 0, width: Layout.sidebarWidth, height: h)
        collapse.frame = NSRect(x: sidebar.isHidden ? 86 : 150, y: 4, width: 32, height: 28)
        let start = sidebar.isHidden ? 130 : left + 22
        back.frame = NSRect(x: start - 6, y: 18, width: 26, height: 28)
        let titleX = start + (back.isHidden ? 0 : 26)
        let searchWidth = min(260, (w - left) * 0.36)
        search.frame = NSRect(x: w - searchWidth - 20, y: 15, width: searchWidth, height: 32)
        plus.frame = NSRect(x: search.frame.minX - 42, y: 15, width: 32, height: 32)
        reload.frame = plus.frame.offsetBy(dx: -35, dy: 0)
        replace.frame = reload.frame.offsetBy(dx: -35, dy: 0)
        let end = replace.isHidden ? reload.frame.minX : replace.frame.minX
        heading.frame = NSRect(x: titleX, y: 18, width: max(0, end - titleX - 10), height: 27)
        heading.toolTip = heading.stringValue
        scroll.frame = NSRect(
            x: left, y: Layout.toolbarHeight, width: w - left, height: h - Layout.toolbarHeight - Layout.footerHeight)
        other?.frame = NSRect(x: left, y: Layout.toolbarHeight, width: w - left, height: h - Layout.toolbarHeight)
        let emptyY = addFromSearch.isHidden ? h / 2 : scroll.frame.midY - 21
        empty.frame = NSRect(x: left, y: emptyY, width: w - left, height: 22)
        addFromSearch.setFrameOrigin(
            NSPoint(x: (scroll.frame.midX - addFromSearch.frame.width / 2).rounded(), y: empty.frame.maxY + 10))
        status.frame = NSRect(x: left + 21, y: h - 32, width: min(265, w - left - 320), height: 20)
        hint.frame = NSRect(x: w - 253, y: h - 32, width: 232, height: 20)
        star.frame = NSRect(
            x: status.frame.minX + status.intrinsicContentSize.width + 10, y: h - 36, width: 25, height: 25)
        change.frame = NSRect(x: w - 163, y: h - 39, width: 148, height: 32)
        clear.frame = change.frame.offsetBy(dx: -90, dy: 0)
        clear.frame.size.width = 90
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        dirtyRect.fill()
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        NSRect(x: left, y: Layout.toolbarHeight - 1, width: bounds.width - left, height: 1).fill()
        if other == nil {
            NSRect(x: left, y: bounds.height - Layout.footerHeight, width: bounds.width - left, height: 1).fill()
        }
        if dragging {
            NSColor.leaf.setStroke()
            let path = NSBezierPath(roundedRect: scroll.frame.insetBy(dx: 4, dy: 3), xRadius: 10, yRadius: 10)
            path.lineWidth = 3
            path.stroke()
        }
    }

    func controlTextDidChange(_ obj: Notification) { model.query = search.stringValue }
    @objc func find() { if window?.attachedSheet == nil { window?.makeFirstResponder(search) } }
    @objc func refresh() { if window?.attachedSheet == nil { model.refresh() } }
    @objc func add() { if window?.attachedSheet == nil { model.modal = .add } }
    @objc func inspect() { if window?.attachedSheet == nil { model.openFile() } }
    @objc func switchSidebar() {
        sidebar.isHidden.toggle()
        needsLayout = true
        needsDisplay = true
    }
    @objc private func replaceApp() {
        guard let app = model.selectedApp, !model.loading, !model.searching, model.modal == nil else { return }
        let rows = model.visible.filter { model.selection.isEmpty || model.selection.contains($0.id) }
        guard !rows.isEmpty else { return }
        model.modal = .replace(ApplicationGroup(id: app, entries: rows, name: displayName(app)))
    }

    @objc private func goBack() { model.selectedApp = nil }
    @objc private func clearSelection() { model.selection = [] }
    @objc private func edit() { model.choose(model.visible, ids: model.selection) }
    @objc private func toggleStar() {
        if let row = model.visible.first(where: { model.selection.contains($0.id) }) { model.toggle(row) }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard model.modal == nil else { return [] }
        dragging = true
        needsDisplay = true
        return .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        dragging = false
        needsDisplay = true
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        draggingExited(sender)
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL],
            let file = urls.first, file.isFileURL
        else { return false }
        model.inspect(file)
        return true
    }
}
