import AppKit
import ServiceManagement

final class SettingsWindow: NSWindow {
    var onChange: (Preferences) -> Void = { _ in }
    var historyCount: () -> Int = { 0 }
    var clearHistory: () -> Void = {}

    private var preferences: Preferences
    private let login = NSSwitch()
    private let menuSwitch = NSSwitch()
    private let light = NSSwitch()
    private let language = NSPopUpButton()
    private let history = label(13, .regular, .labelColor)
    private let detail = label(11, .regular, .secondaryLabelColor)
    private var previews = [AppearanceButton]()
    private lazy var clear = NSButton(title: "", target: self, action: #selector(confirmClear))
    private lazy var approval = NSButton(title: "", target: self, action: #selector(openLoginItems))
    private lazy var check = NSButton(title: "", target: self, action: #selector(checkUpdates))
    private var checkTask: Task<Void, Never>?

    init(preferences: Preferences) {
        self.preferences = preferences
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 472, height: 558),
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

        heading("Data", 392)
        row("clock.arrow.circlepath", "History", 438, field: history)
        clear.title = L10n.text("Clear History…")
        clear.sizeToFit()
        place(clear, 440 - clear.frame.width, 423, clear.frame.width, 30)

        row("slider.horizontal.3", "Preferences", 479)
        let reset = NSButton(title: L10n.text("Reset Settings…"), target: self, action: #selector(confirmReset))
        reset.sizeToFit()
        place(reset, 440 - reset.frame.width, 464, reset.frame.width, 30)

        let version = label(12, .medium, .secondaryLabelColor)
        version.stringValue = "Doyi  " + Releases.installed
        place(version, 26, 525, 125, 19)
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
        place(project, start - 82, 522, 64, 22)
        place(check, start - 4, 522, checkWidth + 6, 22)
    }

    func update(_ value: Preferences) {
        let translated = value.language != preferences.language
        preferences = value
        if translated { buildContent() }
        for preview in previews {
            preview.state = value.theme == preview.theme ? .on : .off
            preview.needsDisplay = true
        }
        language.selectItem(at: Preferences.Language.allCases.firstIndex(of: value.language)!)
        menuSwitch.state = value.showInMenuBar ? .on : .off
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
        var next = preferences
        if sender === menuSwitch { next.showInMenuBar = enabled }
        if sender === light { next.automaticLightweight = enabled }
        onChange(next)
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
            "Reset appearance, language and menu bar options. Keep login items, history, favorites and default apps.",
            "Reset"
        ) { [weak self] in
            self?.onChange(Preferences())
        }
    }

    @objc private func openProject() { NSWorkspace.shared.open(Releases.project) }

    func cancelCheck() { checkTask?.cancel() }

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
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        for (top, height) in [(29, 161), (233, 140), (417, 83)] {
            let rect = NSRect(x: 22, y: CGFloat(top), width: bounds.width - 44, height: CGFloat(height))
            let card = NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12)
            NSColor.white.withAlphaComponent(dark ? 0.055 : 0.75).setFill()
            card.fill()
            NSColor.labelColor.withAlphaComponent(0.065).setStroke()
            card.stroke()
        }
        NSColor.separatorColor.withAlphaComponent(0.12).setFill()
        for y in [146, 274, 315, 458] {
            NSRect(x: 38, y: CGFloat(y), width: bounds.width - 76, height: 0.5).fill()
        }
    }
}
