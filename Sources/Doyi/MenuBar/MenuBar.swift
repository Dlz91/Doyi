import AppKit

@MainActor
final class MenuBar: NSObject, NSMenuDelegate {
    enum Action {
        case open, inspect, search, settings
        case page(Page)
        case change(Entry)
        case apply(Change, undo: Bool)
        case toggleLightweight
    }

    static let favoriteLimit = 16
    private static let inlineLimit = 4
    let menu = NSMenu()
    private let service: any HandlerService
    private var item: NSStatusItem?
    var favorites: () -> [Entry] = { [] }
    var recent: () -> Change? = { nil }
    var perform: (Action) -> Void = { _ in }
    var trackingChanged: (Bool) -> Void = { _ in }
    private(set) var tracking = false
    var lightweight = true
    var isBusy: () -> Bool = { false }
    var isEnabled: Bool { item != nil }

    init(service: any HandlerService = DefaultAppService()) {
        self.service = service
        super.init()
        menu.delegate = self
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if enabled {
            let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            status.button?.image = MenuIcon.make()
            status.menu = menu
            item = status
            updateLanguage()
        } else if let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
            menu.removeAllItems()
        }
    }

    func updateLanguage() {
        item?.button?.toolTip = L10n.text("Doyi · Default Apps")
        item?.button?.setAccessibilityLabel(L10n.text("Doyi"))
    }

    @discardableResult
    private func add(_ title: String, to menu: NSMenu, action: Action) -> NSMenuItem {
        let row = menu.addItem(withTitle: title, action: #selector(selectItem(_:)), keyEquivalent: "")
        row.target = self
        row.representedObject = action
        return row
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        tracking = true
        trackingChanged(true)
    }

    func menuDidClose(_ menu: NSMenu) {
        guard menu === self.menu else { return }
        tracking = false
        trackingChanged(false)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === self.menu {
            populateRoot()
        } else if let entry = menu.supermenu?.items.first(where: { $0.submenu === menu })?.representedObject as? Entry {
            populateApplications(for: entry, in: menu)
        }
    }

    private func populateRoot() {
        menu.removeAllItems()
        add(L10n.text("Show Doyi"), to: menu, action: .open)
        add(L10n.text("Inspect File…"), to: menu, action: .inspect)
        add(L10n.text("Search Types or Apps…"), to: menu, action: .search)
        menu.addItem(.separator())

        let entries = favorites().prefix(Self.favoriteLimit)
        if !entries.isEmpty {
            menu.addItem(.sectionHeader(title: L10n.text("Switch Default App")))
            for entry in entries.prefix(Self.inlineLimit) { addType(entry, to: menu) }
            if entries.count > Self.inlineLimit {
                let more = NSMenu()
                menu.addItem(withTitle: L10n.text("More Favorites"), action: nil, keyEquivalent: "").submenu = more
                for entry in entries.dropFirst(Self.inlineLimit) { addType(entry, to: more) }
                more.addItem(.separator())
                add(L10n.text("Show All Favorites"), to: more, action: .page(.favorites))
            }
        } else {
            add(L10n.text("Manage Favorites…"), to: menu, action: .page(.favorites))
        }
        menu.addItem(.separator())
        if isBusy() {
            menu.addItem(.sectionHeader(title: L10n.text("Verifying change…")))
        } else if let change = recent(), let reverse = change.reverse {
            let tag = change.tags.components(separatedBy: "   ").first ?? change.title
            add(
                L10n.text("Restore %@ to %@…", tag, displayName(reverse.after)),
                to: menu, action: .apply(reverse, undo: true))
        }
        add(Page.history.title, to: menu, action: .page(.history))
        menu.addItem(.separator())
        let toggle = add(L10n.text("Automatic Lightweight Mode"), to: menu, action: .toggleLightweight)
        toggle.state = lightweight ? .on : .off
        toggle.toolTip = L10n.text("Release the interface when you close the window.")
        let settings = add(L10n.text("Settings…"), to: menu, action: .settings)
        settings.image = symbol("gearshape")
        settings.keyEquivalent = ","
        menu.addItem(
            withTitle: L10n.text("Quit Doyi"), action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        ).target = NSApp
    }

    private func addType(_ source: Entry, to menu: NSMenu) {
        var entry = source
        entry.app = service.current(entry.id)
        let name = entry.tags.first.map { "." + $0 } ?? entry.id.raw + ":"
        let row = menu.addItem(withTitle: name + "   ·   " + entry.appName, action: nil, keyEquivalent: "")
        row.toolTip = entry.title + "   ·   " + entry.id.raw
        row.representedObject = entry
        let applications = NSMenu()
        applications.delegate = self
        row.submenu = applications
    }

    // Resolve candidates only for the type the pointer actually reaches.
    private func populateApplications(for entry: Entry, in menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(.sectionHeader(title: entry.ambiguous ? entry.id.raw : entry.title))
        var apps = Recommendation.ranked([entry.id], using: service).map(\.id)
        if let current = entry.app {
            apps.removeAll { sameApp(current, $0) }
            apps.insert(current, at: 0)
        }
        for app in apps {
            let row: NSMenuItem
            if let change = Updates.plan([entry], to: app).first {
                row = add(displayName(app) + "…", to: menu, action: .apply(change, undo: false))
            } else {
                row = menu.addItem(withTitle: displayName(app), action: nil, keyEquivalent: "")
                row.state = .on
            }
            row.toolTip = app.path
        }
        if !apps.isEmpty { menu.addItem(.separator()) }
        add(L10n.text("More Options…"), to: menu, action: .change(entry))
    }

    @objc private func selectItem(_ sender: NSMenuItem) {
        guard let action = sender.representedObject as? Action else { return }
        perform(action)
    }
}
