import AppKit
import ServiceManagement
import UniformTypeIdentifiers

final class SettingsWindow: NSWindow {
    var onChange: (Preferences) -> Void = { _ in }
    var historyCount: () -> Int = { 0 }
    var clearHistory: () -> Void = {}
    var dataModel: () -> AssociationModel? = { nil }
    var reviewDefaults: ([Change]) -> Void = { _ in }
    private let importing = NSButton(title: "", target: nil, action: nil)
    private let exporting = NSButton(title: "", target: nil, action: nil)
    private let progress = NSProgressIndicator()
    private var transfer: Task<Void, Never>?

    private var preferences: Preferences
    private let login = NSSwitch()
    private let menuSwitch = NSSwitch()
    private let light = NSSwitch()
    private let experiments = NSSwitch()
    private let decreaseBackups = NSButton()
    private let increaseBackups = NSButton()
    private let backupCount = label(13, .regular, .labelColor)
    private let language = NSPopUpButton()
    private let history = label(13, .regular, .labelColor)
    private let detail = label(11, .regular, .secondaryLabelColor)
    private var previews = [AppearanceButton]()
    private lazy var clear = NSButton(title: "", target: self, action: #selector(confirmClear))
    private lazy var approval = NSButton(title: "", target: self, action: #selector(openLoginItems))
    private lazy var check = NSButton(title: "", target: self, action: #selector(checkUpdates))
    private var checkTask: Task<Void, Never>?

    private static func backupHeight(for preferences: Preferences) -> CGFloat {
        preferences.experimentalFeatures ? 41 : 0
    }

    init(preferences: Preferences) {
        self.preferences = preferences
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 472, height: 647 + Self.backupHeight(for: preferences)),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        buildContent()
        update(preferences)
        center()
    }

    private func buildContent() {
        title = L10n.text("Settings")
        let view = SettingsBackground(frame: contentView!.bounds)
        view.backupHeight = Self.backupHeight(for: preferences)
        contentView = view

        func place(_ item: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
            item.frame = NSRect(x: x, y: y, width: width, height: height)
            view.addSubview(item)
        }
        func heading(_ key: String, _ y: CGFloat) {
            let text = label(13, .semibold, .labelColor)
            text.stringValue = L10n.text(key)
            place(text, 26, y, 400, 19)
        }
        func row(_ name: String, _ key: String, _ y: CGFloat, field: NSTextField? = nil) {
            let icon = NSImageView()
            icon.setAccessibilityElement(false)
            icon.image = symbol(name, size: 14)
            icon.contentTintColor = .leaf
            place(icon, 37, y - 10, 20, 20)
            let text = field ?? label(13, .regular, .labelColor)
            text.stringValue = L10n.text(key)
            place(text, 66, y - 9, 240, 19)
        }
        func toggle(_ control: NSSwitch, _ name: String, _ key: String, _ y: CGFloat) {
            row(name, key, y)
            control.setAccessibilityLabel(L10n.text(key))
            control.target = self
            control.action = #selector(switchChanged(_:))
            control.controlSize = .small
            control.sizeToFit()
            place(
                control, 434 - control.frame.width, y - control.frame.height / 2, control.frame.width,
                control.frame.height)
        }

        heading("Appearance", 6)
        previews = Preferences.Theme.allCases.enumerated().map { index, theme in
            let button = AppearanceButton(theme: theme, target: self, action: #selector(pickTheme(_:)))
            place(button, 40 + CGFloat(index) * 134, 41, 124, 94)
            return button
        }
        row("globe", "Language", 168)
        language.removeAllItems()
        language.addItems(withTitles: Preferences.Language.allCases.map(\.title))
        language.setAccessibilityLabel(L10n.text("Language"))
        language.target = self
        language.action = #selector(pickLanguage)
        place(language, 285, 153, 154, 30)

        heading("General", 208)
        toggle(login, "power", "Launch at Login", 254)
        approval.title = L10n.text("System Settings")
        approval.isBordered = false
        approval.contentTintColor = .linkColor
        place(approval, 260, 242, 130, 24)
        toggle(menuSwitch, "menubar.rectangle", "Show Doyi in Menu Bar", 295)
        toggle(light, "leaf", "Automatic Lightweight Mode", 337)
        place(detail, 66, 348, 365, 18)

        toggle(experiments, "flask", "Experimental Features", 394)
        let hint = label(11, .regular, .secondaryLabelColor)
        hint.stringValue = L10n.text("Show Clear Default in the shortcut menu for custom file types.")
        experiments.setAccessibilityHelp(hint.stringValue)
        place(hint, 66, 405, 365, 18)

        if preferences.experimentalFeatures {
            let title = label(13, .regular, .labelColor)
            title.stringValue = L10n.text("Association Backups")
            place(title, 66, 441, 180, 19)
            backupCount.alignment = .right
            backupCount.toolTip = L10n.text("Older copies are removed after the next association backup is verified.")
            place(backupCount, 252, 441, 118, 19)

            func backupButton(_ button: NSButton, _ image: String, _ hint: String, _ x: CGFloat) {
                button.bezelStyle = .circular
                button.controlSize = .small
                button.image = symbol(image, size: 12)
                button.imagePosition = .imageOnly
                button.toolTip = L10n.text(hint)
                button.setAccessibilityLabel(L10n.text(hint))
                button.isContinuous = true
                button.target = self
                button.action = #selector(changeBackupLimit(_:))
                place(button, x, 438, 24, 24)
            }
            backupButton(decreaseBackups, "minus", "Keep fewer backups", 380)
            backupButton(increaseBackups, "plus", "Keep more backups", 410)
        }

        let dataTop = view.dataTop
        heading("Data", dataTop - 25)
        row("clock.arrow.circlepath", "History", dataTop + 21, field: history)
        clear.title = L10n.text("Clear History…")
        clear.sizeToFit()
        place(clear, 440 - clear.frame.width, dataTop + 6, clear.frame.width, 30)

        row("slider.horizontal.3", "Preferences", dataTop + 62)
        let reset = NSButton(title: L10n.text("Reset Settings…"), target: self, action: #selector(confirmReset))
        reset.sizeToFit()
        place(reset, 440 - reset.frame.width, dataTop + 47, reset.frame.width, 30)

        row("arrow.up.arrow.down", "Configuration", dataTop + 103)
        exporting.title = L10n.text("Export…")
        importing.title = L10n.text("Import…")
        var edge: CGFloat = 440
        for button in [exporting, importing] {
            button.target = self
            button.action = #selector(transferConfiguration(_:))
            button.sizeToFit()
            edge -= button.frame.width
            place(button, edge, dataTop + 88, button.frame.width, 30)
            edge -= 3
        }
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        place(progress, edge - 23, dataTop + 95, 16, 16)

        let version = label(12, .medium, .secondaryLabelColor)
        version.stringValue = L10n.text("Doyi") + "  " + Releases.installed
        place(version, 26, dataTop + 141, 125, 19)
        let project = NSButton(title: "GitHub ↗", target: self, action: #selector(openProject))
        project.font = .systemFont(ofSize: 12)
        project.isBordered = false
        project.contentTintColor = .leaf
        check.isBordered = false
        check.contentTintColor = .leaf
        check.font = .systemFont(ofSize: 12, weight: .medium)
        check.title = L10n.text(checkTask == nil ? "Check for Updates…" : "Checking…")
        check.sizeToFit()
        let checkWidth = max(check.frame.width, 88)
        let start = 446 - checkWidth
        place(project, start - 82, dataTop + 138, 64, 22)
        place(check, start - 4, dataTop + 138, checkWidth + 6, 22)
    }

    func update(_ value: Preferences) {
        let translated = value.language != preferences.language
        let delta = Self.backupHeight(for: value) - Self.backupHeight(for: preferences)
        preferences = value
        if delta != 0 {
            var resized = frame
            resized.origin.y -= delta
            resized.size.height += delta
            setFrame(resized, display: false)
        }
        if translated || delta != 0 { buildContent() }
        for preview in previews {
            preview.state = value.theme == preview.theme ? .on : .off
            preview.needsDisplay = true
        }
        language.selectItem(at: Preferences.Language.allCases.firstIndex(of: value.language)!)
        menuSwitch.state = value.showInMenuBar ? .on : .off
        experiments.state = value.experimentalFeatures ? .on : .off
        decreaseBackups.isEnabled = value.backupLimit > Preferences.backupLimits.lowerBound
        increaseBackups.isEnabled = value.backupLimit < Preferences.backupLimits.upperBound
        backupCount.stringValue = L10n.text("Keep last %ld", value.backupLimit)
        light.isEnabled = value.showInMenuBar
        light.state = value.showInMenuBar && value.automaticLightweight ? .on : .off
        if !value.showInMenuBar {
            detail.stringValue = L10n.text("Doyi quits when you close the last window.")
        } else if value.automaticLightweight {
            detail.stringValue = L10n.text("Release window memory and keep the menu bar icon.")
        } else {
            detail.stringValue = L10n.text("Keep Doyi in memory for faster reopening.")
        }
        refresh()
    }

    func refresh() {
        let status = SMAppService.mainApp.status
        login.state = status == .enabled ? .on : .off
        approval.isHidden = status != .requiresApproval
        login.toolTip =
            preferences.showInMenuBar
            ? L10n.text("Start in the menu bar without opening a window.") : L10n.text("Open the main window at login.")
        let count = historyCount()
        history.stringValue = L10n.text("History") + "  ·  " + String(count)
        clear.isEnabled = count > 0
    }

    override func becomeKey() {
        super.becomeKey()
        refresh()
    }

    @objc private func pickTheme(_ sender: AppearanceButton) {
        var next = preferences
        next.theme = sender.theme
        onChange(next)
    }

    @objc private func pickLanguage() {
        var next = preferences
        next.language = Preferences.Language.allCases[language.indexOfSelectedItem]
        onChange(next)
    }

    @objc private func changeBackupLimit(_ sender: NSButton) {
        guard preferences.experimentalFeatures, sender.isEnabled else { return }
        var next = preferences
        next.backupLimit += sender === increaseBackups ? 1 : -1
        onChange(next)
    }

    @objc private func switchChanged(_ sender: NSSwitch) {
        let enabled = sender.state == .on
        if sender === login {
            let service = SMAppService.mainApp
            do {
                if enabled {
                    if service.status != .requiresApproval { try service.register() }
                    if service.status == .requiresApproval { openLoginItems() }
                } else {
                    try service.unregister()
                }
            } catch {
                NSAlert(error: error).beginSheetModal(for: self)
            }
            refresh()
            return
        }
        if sender === experiments {
            if enabled && !preferences.experimentalFeatures { sender.state = .off }
            confirmIfEnablingExperiments(enabled) { window in
                var next = window.preferences
                next.experimentalFeatures = enabled
                window.onChange(next)
            }
            return
        }
        var next = preferences
        if sender === menuSwitch { next.showInMenuBar = enabled }
        if sender === light { next.automaticLightweight = enabled }
        onChange(next)
    }

    private func confirmIfEnablingExperiments(
        _ enabled: Bool, importing: Bool = false, perform: @escaping (SettingsWindow) -> Void
    ) {
        guard enabled, !preferences.experimentalFeatures else {
            perform(self)
            return
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.text("Enable experimental features?")
        alert.informativeText = L10n.text(
            "Enabling this option adds Remove and Clear Default to the shortcut menu. It does not change your default apps.\n\nClearing a default restarts Launch Services for your account and may briefly interrupt opening files. You can’t undo it from History."
        )
        alert.addButton(withTitle: L10n.text("Cancel")).keyEquivalent = "\r"
        alert.addButton(withTitle: importing ? L10n.text("Enable and Import") : L10n.text("Enable"))
        alert.beginSheetModal(for: self) { [weak self] response in
            guard response == .alertSecondButtonReturn, let self else { return }
            perform(self)
        }
    }

    @objc private func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    private func confirm(_ title: String, _ message: String, _ action: String, perform: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = L10n.text(title)
        alert.informativeText = L10n.text(message)
        alert.addButton(withTitle: L10n.text("Cancel")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text(action)).hasDestructiveAction = true
        alert.beginSheetModal(for: self) { result in
            if result == .alertSecondButtonReturn { perform() }
        }
    }

    @objc private func transferConfiguration(_ sender: NSButton) {
        guard transfer == nil, dataModel() != nil else { return }
        let reading = sender === importing
        let panel: NSSavePanel
        if reading {
            let open = NSOpenPanel()
            open.canChooseDirectories = false
            open.allowsMultipleSelection = false
            panel = open
        } else {
            panel = NSSavePanel()
            panel.nameFieldStringValue = "Doyi.json"
            panel.message = L10n.text(
                "Includes preferences, favorites, custom types and default apps. Excludes history and login items.")
        }
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: self) { [weak self] result in
            guard result == .OK, let self, let url = panel.url, let model = self.dataModel() else { return }
            self.startTransfer(url, reading: reading, model: model)
        }
    }

    private func startTransfer(_ url: URL, reading: Bool, model: AssociationModel) {
        importing.isEnabled = false
        exporting.isEnabled = false
        progress.startAnimation(nil)
        let configuration = DoyiConfiguration(model: model, preferences: preferences)
        let service = model.service
        let job = Task.detached(priority: .userInitiated) { () throws -> DoyiConfiguration.Import? in
            if reading { return try DoyiConfiguration.read(from: url, service: service) }
            try configuration.export(to: url, service: service)
            return nil
        }
        transfer = Task { [weak self] in
            let result = await withTaskCancellationHandler {
                await job.result
            } onCancel: {
                job.cancel()
            }
            guard let self, !Task.isCancelled else { return }
            self.transfer = nil
            self.progress.stopAnimation(nil)
            self.importing.isEnabled = true
            self.exporting.isEnabled = true
            switch result {
            case .success(let plan):
                if let plan { self.reviewImport(plan) }
            case .failure(let error):
                let alert = NSAlert(error: error)
                if reading && (error as? CocoaError)?.code == .fileReadCorruptFile {
                    alert.messageText = L10n.text("Invalid configuration")
                    alert.informativeText = L10n.text("Choose a supported JSON file exported by Doyi.")
                }
                await alert.beginSheetModal(for: self)
            }
        }
    }

    func reviewImport(_ plan: DoyiConfiguration.Import) {
        let config = plan.configuration
        let alert = NSAlert()
        alert.messageText = L10n.text("Import configuration?")
        var lines = [
            L10n.text(
                "Merge %ld custom types and %ld favorites with your current list.",
                config.extensions.count + config.schemes.count, config.favorites.count),
            L10n.text("Default apps stay unchanged until you review and apply them separately."),
        ]
        if plan.skipped > 0 {
            lines.append(L10n.text("Skipped %ld associations with unavailable types or apps.", plan.skipped))
        }
        alert.informativeText = lines.joined(separator: "\n\n")
        let restoreTitle: String
        if let enabled = config.preferences.experimentalFeatures {
            restoreTitle =
                enabled
                ? L10n.text("Restore settings and enable experimental features")
                : L10n.text("Restore settings and disable experimental features")
        } else {
            restoreTitle = L10n.text("Restore appearance, language and menu bar options")
        }
        let prefs = NSButton(checkboxWithTitle: restoreTitle, target: nil, action: nil)
        prefs.state = .on
        let review = NSButton(
            checkboxWithTitle: L10n.text("Review %ld default app changes", plan.changes.count),
            target: nil, action: nil)
        review.state = .off
        review.isEnabled = !plan.changes.isEmpty
        let stack = NSStackView(views: [prefs, review])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.frame.size = stack.fittingSize
        alert.accessoryView = stack
        alert.addButton(withTitle: L10n.text("Import"))
        alert.addButton(withTitle: L10n.text("Cancel")).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: self) { [weak self] response in
            guard response == .alertFirstButtonReturn, let self else { return }
            let restore = prefs.state == .on
            let enable = restore && config.preferences.experimentalFeatures == true
            self.confirmIfEnablingExperiments(enable, importing: true) { window in
                guard let model = window.dataModel() else { return }
                if restore { window.onChange(config.preferences.applying(to: window.preferences)) }
                model.merge(config)
                if review.state == .on && !plan.changes.isEmpty { window.reviewDefaults(plan.changes) }
            }
        }
    }

    @objc private func confirmClear() {
        confirm(
            "Clear change history?", "You will lose the undo history. Your default apps will stay the same.",
            "Clear History"
        ) { [weak self] in
            self?.clearHistory()
            self?.refresh()
        }
    }

    @objc private func confirmReset() {
        confirm(
            "Reset Doyi settings?",
            "Reset preferences, including the backup limit, and turn off experimental features. Keep login items, history, favorites and default apps.",
            "Reset"
        ) { [weak self] in
            self?.onChange(Preferences())
        }
    }

    @objc private func openProject() { NSWorkspace.shared.open(Releases.project) }

    func cancelTasks() {
        checkTask?.cancel()
        transfer?.cancel()
    }

    @objc private func checkUpdates() {
        guard checkTask == nil else { return }
        check.isEnabled = false
        check.title = L10n.text("Checking…")
        checkTask = Task { [weak self] in
            let result: Result<String?, Error>
            do { result = .success(try await Releases.availableVersion()) } catch { result = .failure(error) }
            guard let self, !Task.isCancelled else { return }
            self.checkTask = nil
            self.check.isEnabled = true
            self.check.title = L10n.text("Check for Updates…")
            let alert = NSAlert()
            switch result {
            case .success(.some(let version)):
                alert.messageText = L10n.text("Doyi %@ is available", version)
            case .success(nil):
                alert.messageText = L10n.text("Doyi is up to date")
            case .failure:
                alert.messageText = L10n.text("Couldn’t check for updates")
                alert.informativeText = L10n.text("Check your connection or view releases on GitHub.")
            }
            alert.addButton(withTitle: L10n.text("Close"))
            alert.addButton(withTitle: L10n.text("View Release"))
            alert.beginSheetModal(for: self) { response in
                if response == .alertSecondButtonReturn { NSWorkspace.shared.open(Releases.latest) }
            }
        }
    }
}

private final class SettingsBackground: NSView {
    var backupHeight: CGFloat = 0
    var dataTop: CGFloat { 473 + backupHeight }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let cards: [(CGFloat, CGFloat)] = [(29, 161), (233, 196 + backupHeight), (dataTop, 124)]
        for (top, height) in cards {
            let rect = NSRect(x: 22, y: top, width: bounds.width - 44, height: height)
            let card = NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12)
            NSColor.white.withAlphaComponent(dark ? 0.055 : 0.75).setFill()
            card.fill()
            NSColor.labelColor.withAlphaComponent(0.065).setStroke()
            card.stroke()
        }
        NSColor.separatorColor.withAlphaComponent(0.12).setFill()
        if backupHeight > 0 {
            NSRect(x: 66, y: 429, width: bounds.width - 104, height: 0.5).fill()
        }
        for y in [146, 274, 315, 373, dataTop + 41, dataTop + 82] {
            NSRect(x: 38, y: y, width: bounds.width - 76, height: 0.5).fill()
        }
    }
}
