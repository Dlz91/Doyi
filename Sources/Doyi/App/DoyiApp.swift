import AppKit

#if !DOYI_CHECKS
    @main
#endif
@MainActor
final class DoyiApp: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private var window: NSWindow?
    private var mainView: MainView? { window?.contentView as? MainView }
    private let menuBar = MenuBar()
    private var preferences: Preferences
    private var settings: SettingsWindow?
    private var dockObservation: NSKeyValueObservation?
    private var hasWindows: Bool { window != nil || settings != nil }
    private var menuToggle: NSMenuItem?
    private static let menuOnly = CommandLine.arguments.contains("--menu-only")
    private var menuModel: AssociationModel?
    private var lightToggle: NSMenuItem?
    private static let idleFootprintLimit: UInt64 = 20_000_000
    private var idleTask: Task<Void, Never>?
    private var handingOff = false
    private var quitting = false

    init(model: AssociationModel? = nil, preferences: Preferences = Preferences(defaults: .standard)) {
        self.preferences = preferences
        menuModel = model
        super.init()
    }

    private var isChanging: Bool {
        (mainView?.model ?? menuModel)?.changes.isBusy ?? false
    }

    private var currentModel: AssociationModel {
        if let model = mainView?.model ?? menuModel { return model }
        let model = AssociationModel()
        menuModel = model
        return model
    }

    static func main() {
        let preferences = Preferences(defaults: .standard)
        L10n.prepareForLaunch(preferences.language)
        let app = NSApplication.shared
        let delegate = DoyiApp(preferences: preferences)
        app.setActivationPolicy(menuOnly ? .accessory : .regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        L10n.use(preferences.language)
        NSApp.appearance = preferences.theme.appearance
        menuBar.favorites = { [weak self] in
            self?.currentModel.menuFavorites(limit: MenuBar.favoriteLimit) ?? []
        }
        menuBar.isBusy = { [weak self] in self?.isChanging ?? false }
        menuBar.recent = { [weak self] in self?.currentModel.lastSingleChange }
        menuBar.perform = { [weak self] action in self?.show(action) }
        menuBar.trackingChanged = { [weak self] tracking in
            self?.idleTask?.cancel()
            if !tracking { self?.scheduleIdleCleanup() }
        }
        updateMenuOptions()
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin =
            event?.eventID == kAEOpenApplication
            && (event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
                || event?.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil)
        if (Self.menuOnly || atLogin) && menuBar.isEnabled {
            NSApp.setActivationPolicy(.accessory)
        } else {
            show(.open)
        }
    }

    // Observe the effective appearance only while the Dock tile is visible.
    private func showInDock() {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        guard dockObservation == nil else { return }
        dockObservation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateDockIcon() }
        }
    }

    private func updateDockIcon() {
        guard hasWindows else { return }
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        if dark, let url = Bundle.main.url(forResource: "DoyiDark", withExtension: "icns") {
            NSApp.applicationIconImage = NSImage(contentsOf: url)
        } else {
            NSApp.applicationIconImage = nil
        }
    }

    private func createWindow() {
        idleTask?.cancel()
        let frame = NSRect(origin: .zero, size: Layout.windowSize)
        let mainView = MainView(frame: frame, model: currentModel)
        menuModel = nil
        let window = NSWindow(
            contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        self.window = window
        window.delegate = self
        window.title = L10n.text("Doyi")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 790, height: 590)
        window.contentView = mainView
        window.center()
        window.setFrameAutosaveName("Doyi.main")
        configureMenu()
        mainView.start()
    }

    private func show(_ action: MenuBar.Action) {
        guard !quitting, !isChanging else { return }
        switch action {
        case .settings:
            openSettings()
            return
        case .toggleLightweight:
            toggleLightweight()
            return
        case .apply(let change, let undo):
            guard window?.attachedSheet == nil, mainView?.model.modal == nil, NSApp.modalWindow == nil else {
                NSApp.activate()
                window?.makeKeyAndOrderFront(nil)
                return
            }
            confirm(change, undo: undo)
            return
        default: break
        }
        showInDock()
        if window == nil { createWindow() }
        guard let window, let mainView else { return }
        NSApp.activate()
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        let model = mainView.model
        guard window.attachedSheet == nil, model.modal == nil, NSApp.modalWindow == nil else { return }
        switch action {
        case .open, .apply, .toggleLightweight, .settings: break
        case .inspect: mainView.inspect()
        case .search: mainView.find()
        case .page(let page):
            model.navigate(to: page)
        case .change(let entry): model.modal = .choose([entry])
        }
    }

    private func confirm(_ change: Change, undo: Bool) {
        idleTask?.cancel()
        let source = change.before.map(displayName) ?? L10n.text("None")
        let destination = displayName(change.after)
        let alert = NSAlert()
        alert.messageText = undo ? L10n.text("Restore default app?") : L10n.text("Change default app?")
        let details = change.tags + "  ·  " + change.id.raw
        alert.informativeText = [
            details, source + "  →  " + destination,
            L10n.text("Applies to every file or link of this type."),
        ].joined(separator: "\n")
        if change.before == nil {
            alert.informativeText += "\n" + L10n.text("There is no previous default to restore.")
        }
        alert.addButton(withTitle: undo ? L10n.text("Restore") : L10n.text("Change"))
        alert.addButton(withTitle: L10n.text("Cancel")).keyEquivalent = "\u{1b}"
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else {
            scheduleIdleCleanup()
            return
        }
        let model = currentModel
        guard let operation = model.changes.start([change]) else { return }
        Task {
            let report = await operation.value
            guard let result = report.results[change.id] else { return }
            if mainView != nil { model.refreshActiveView() }
            if result != .verified && result != .unchanged {
                let message = NSAlert()
                message.messageText = result.message
                message.informativeText = details
                message.runModal()
            }
            settings?.refresh()
            scheduleIdleCleanup()
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { !isChanging && sender.attachedSheet == nil }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        if closing === settings {
            settings?.cancelTasks()
            settings = nil
        } else if closing === window {
            mainView?.model.cancelLoad()
            window = nil
            AppArtwork.clear()
            if settings != nil { configureMenu() }
        } else {
            return
        }
        guard !hasWindows, menuBar.isEnabled, !quitting else { return }
        menuModel = nil
        dockObservation = nil
        NSApp.setActivationPolicy(.accessory)
        if menuBar.lightweight { enterLightweightMode() }
    }

    // Menu rendering and confirmation alerts can also warm AppKit's caches.
    // Check once after interaction ends, not on a repeating background timer.
    private func scheduleIdleCleanup() {
        idleTask?.cancel()
        guard !hasWindows, menuBar.lightweight, menuBar.isEnabled, !quitting else { return }
        idleTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            guard let self, !self.hasWindows, !self.menuBar.tracking, !self.isChanging,
                NSApp.modalWindow == nil, self.menuBar.lightweight, self.menuBar.isEnabled
            else { return }
            self.menuBar.menu.removeAllItems()
            self.menuModel = nil
            var usage = rusage_info_v4()
            let result = withUnsafeMutablePointer(to: &usage) { pointer in
                pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
                }
            }
            if result == 0 && usage.ri_phys_footprint > Self.idleFootprintLimit { self.enterLightweightMode() }
        }
    }

    // AppKit keeps window caches alive after close. Hand off to the same signed
    // app without constructing any windows. Keep this menu if launch fails.
    private func enterLightweightMode() {
        guard !handingOff, !quitting, !hasWindows, menuBar.isEnabled, menuBar.lightweight,
            Bundle.main.bundleURL.pathExtension == "app"
        else { return }
        handingOff = true
        Task {
            defer {
                if handingOff && quitting { NSApp.reply(toApplicationShouldTerminate: true) }
                handingOff = false
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.addsToRecentItems = false
            config.createsNewApplicationInstance = true
            config.arguments = ["--menu-only"]
            do {
                let next = try await NSWorkspace.shared.openApplication(
                    at: Bundle.main.bundleURL, configuration: config)
                guard next.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
                for _ in 0..<100 {
                    if next.isFinishedLaunching || next.isTerminated { break }
                    try await Task.sleep(for: .milliseconds(50))
                }
                guard next.isFinishedLaunching, !next.isTerminated, !hasWindows,
                    menuBar.isEnabled, menuBar.lightweight, !quitting, !menuBar.tracking, !isChanging,
                    NSApp.modalWindow == nil
                else {
                    next.terminate()
                    return
                }
                handingOff = false
                NSApp.terminate(nil)
            } catch {
                NSLog("Doyi: %@", error.localizedDescription)
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isChanging { return .terminateCancel }
        quitting = true
        if handingOff { return .terminateLater }
        return .terminateNow
    }

    @objc private func openSettings() {
        guard !quitting, !isChanging else { return }
        idleTask?.cancel()
        showInDock()
        if settings == nil {
            let panel = SettingsWindow(preferences: preferences)
            panel.delegate = self
            panel.onChange = { [weak self] in self?.apply($0) }
            panel.dataModel = { [weak self] in
                guard let self, self.canEditData else { return nil }
                return self.currentModel
            }
            panel.reviewDefaults = { [weak self] changes in
                guard let self, self.canEditData else { return }
                self.show(.open)
                self.mainView?.model.modal = .restoreDefaults(changes)
            }
            panel.historyCount = { [weak self] in self?.currentModel.history.count ?? 0 }
            panel.clearHistory = { [weak self] in
                guard let self, self.canEditData else { return }
                self.currentModel.changes.history.clear()
            }
            settings = panel
            if window == nil { configureMenu() }
        }
        settings?.refresh()
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }

    private var canEditData: Bool {
        guard !isChanging, window?.attachedSheet == nil, mainView?.model.modal == nil else {
            window?.makeKeyAndOrderFront(nil)
            return false
        }
        return true
    }

    private func apply(_ next: Preferences) {
        let languageChanged = next.language != preferences.language
        if languageChanged && !canEditData {
            settings?.update(preferences)
            return
        }
        idleTask?.cancel()
        if next.theme != preferences.theme { NSApp.appearance = next.theme.appearance }
        preferences = next
        preferences.save(to: .standard)
        if languageChanged {
            L10n.use(next.language)
            if let window {
                window.title = L10n.text("Doyi")
                mainView?.relocalize(in: window)
            }
            menuBar.updateLanguage()
            configureMenu()
        }
        updateMenuOptions()
        settings?.update(preferences)
        if !hasWindows && menuBar.lightweight { enterLightweightMode() }
    }

    private func updateMenuOptions() {
        menuBar.setEnabled(preferences.showInMenuBar)
        menuBar.lightweight = preferences.showInMenuBar && preferences.automaticLightweight
        menuToggle?.state = menuBar.isEnabled ? .on : .off
        lightToggle?.state = menuBar.lightweight ? .on : .off
        lightToggle?.isEnabled = menuBar.isEnabled
    }

    @objc private func toggleLightweight() {
        guard menuBar.isEnabled else { return }
        var next = preferences
        next.automaticLightweight.toggle()
        apply(next)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show(.open)
        return false
    }

    @objc private func toggleMenuBar(_ sender: NSMenuItem) {
        var next = preferences
        next.showInMenuBar.toggle()
        apply(next)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        settings?.refresh()
        if NSApp.keyWindow !== settings || settings == nil { mainView?.becameActive() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !menuBar.isEnabled }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem === lightToggle { return menuBar.isEnabled }
        return !quitting && !isChanging
    }

    @objc private func showAbout() {
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: L10n.text("Doyi")])
    }

    private func configureMenu() {
        let main = NSMenu()
        func menu(_ name: String) -> NSMenu {
            let menu = NSMenu(title: name)
            let parent = NSMenuItem()
            parent.submenu = menu
            main.addItem(parent)
            return menu
        }
        let app = menu(L10n.text("Doyi"))
        app.addItem(withTitle: L10n.text("About Doyi"), action: #selector(showAbout), keyEquivalent: "").target = self
        app.addItem(.separator())
        app.addItem(withTitle: L10n.text("Settings…"), action: #selector(openSettings), keyEquivalent: ",").target =
            self
        app.addItem(.separator())
        app.addItem(withTitle: L10n.text("Hide Doyi"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: L10n.text("Quit Doyi"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = menu(L10n.text("File"))
        file.addItem(withTitle: L10n.text("Inspect File…"), action: #selector(MainView.inspect), keyEquivalent: "o")
            .target = mainView
        file.addItem(withTitle: L10n.text("Add Type…"), action: #selector(MainView.add), keyEquivalent: "n").target =
            mainView
        file.addItem(withTitle: L10n.text("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let edit = menu(L10n.text("Edit"))
        edit.addItem(withTitle: L10n.text("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L10n.text("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L10n.text("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(
            withTitle: L10n.text("Select All"), action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(withTitle: L10n.text("Search"), action: #selector(MainView.find), keyEquivalent: "f").target =
            mainView
        let view = menu(L10n.text("View"))
        view.addItem(withTitle: L10n.text("Refresh"), action: #selector(MainView.refresh), keyEquivalent: "r").target =
            mainView
        view.addItem(
            withTitle: L10n.text("Toggle Sidebar"), action: #selector(MainView.switchSidebar), keyEquivalent: "s"
        ).target = mainView
        view.items.last?.keyEquivalentModifierMask = [.command, .control]
        view.addItem(.separator())
        let toggle = view.addItem(
            withTitle: L10n.text("Show Doyi in Menu Bar"),
            action: #selector(toggleMenuBar(_:)), keyEquivalent: "")
        menuToggle = toggle
        toggle.target = self
        toggle.state = menuBar.isEnabled ? .on : .off
        let light = view.addItem(
            withTitle: L10n.text("Automatic Lightweight Mode"),
            action: #selector(toggleLightweight), keyEquivalent: "")
        light.target = self
        light.state = menuBar.lightweight ? .on : .off
        lightToggle = light
        light.isEnabled = menuBar.isEnabled
        NSApp.mainMenu = main
        // Installing the main menu resets its first title to the name from the app bundle.
        main.items.first?.title = app.title
    }
}
