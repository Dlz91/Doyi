import AppKit
import UniformTypeIdentifiers

final class ChangeSheet: NSWindow, NSSearchFieldDelegate {
    private let model: AssociationModel
    private var entries = [Entry]()
    private var info: FileInfo?
    private var undo = false
    private var restoring = false
    private var replacement: ReplacementView?
    private var candidates = [Recommendation]()
    private var changes = [Change]()
    private var excluded = Set<Target>()
    private var manual = false
    private var unsupported = 0
    private enum Phase { case selecting, reviewing, applying, stopping, completed }
    private var phase: Phase = .selecting
    private var report: ChangeReport?
    private var processed = 0
    private var lookup: Task<[Recommendation], Never>?
    private let currentIcon = NSImageView()
    private var names = [URL: String]()
    private let heading = label(18, .semibold, .labelColor)
    private let note = label(12, .regular, .secondaryLabelColor)
    private let search = NSSearchField()
    private let list = ItemList()
    private let empty = label(13, .regular, .secondaryLabelColor)
    private lazy var other = NSButton(title: "", target: self, action: #selector(otherAction))
    private lazy var all = NSButton(title: "", target: self, action: #selector(toggleAll))
    private lazy var cancel = NSButton(title: L10n.text("Cancel"), target: self, action: #selector(closeSheet))
    private lazy var applyButton = NSButton(title: "", target: self, action: #selector(apply))

    init(model: AssociationModel, modal: Modal) {
        self.model = model
        var height: CGFloat = 490
        switch modal {
        case .choose(let selected): entries = selected
        case .replace(let source):
            entries = source.entries
            height = min(490, 164 + 53 * CGFloat(max(3, entries.count)))
        case .inspect(let file):
            info = file
            entries = [file.entry]
        case .restoreDefaults(let items):
            changes = items
            restoring = true
        case .undo(let items):
            changes = items
            undo = true
        case .add: preconditionFailure("Add uses its own panel")
        }
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 570, height: height), styleMask: [.titled], backing: .buffered,
            defer: false)
        isReleasedWhenClosed = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        heading.frame = NSRect(x: 23, y: height - 40, width: 524, height: 25)
        note.frame = NSRect(x: 23, y: height - 112, width: 524, height: 66)
        note.lineBreakMode = .byWordWrapping
        note.maximumNumberOfLines = 4
        search.frame = NSRect(x: 23, y: 342, width: 524, height: 30)
        search.placeholderString = L10n.text("Search recommended apps")
        search.delegate = self
        empty.frame = NSRect(x: 18, y: 202, width: 534, height: 32)
        empty.alignment = .center
        other.frame = NSRect(x: 15, y: 15, width: 122, height: 32)
        all.frame = NSRect(x: 140, y: 15, width: 106, height: 32)
        cancel.keyEquivalent = "\u{1b}"
        applyButton.frame = NSRect(x: 418, y: 15, width: 137, height: 32)
        applyButton.bezelColor = .leaf
        currentIcon.frame = NSRect(x: 22, y: 427, width: 44, height: 44)
        currentIcon.imageScaling = .scaleProportionallyUpOrDown
        for view in [currentIcon, heading, note, search, list, empty, other, all, cancel, applyButton] {
            contentView?.addSubview(view)
        }
        if case .replace(let source) = modal {
            showReplacement(source, height: height)
        } else if undo || restoring {
            preview()
        } else {
            loadRecommendations()
        }
    }

    private func showReplacement(_ source: ApplicationGroup, height: CGFloat) {
        phase = .reviewing
        for view in [currentIcon, heading, search, list, empty, other, all] { view.isHidden = true }
        let draft = ReplacementView(source: source, model: model, height: height - 56)
        draft.onEdit = { [weak self] changes in
            self?.changes = changes
            self?.applyButton.isEnabled = !changes.isEmpty
        }
        replacement = draft
        contentView?.addSubview(draft)
        cancel.frame = NSRect(x: 312, y: 15, width: 100, height: 32)
        note.stringValue = L10n.text("macOS may ask you to confirm each change.")
        note.frame = NSRect(x: 22, y: 20, width: 284, height: 18)
        applyButton.title = L10n.text("Confirm Replacement")
        applyButton.isEnabled = false
    }

    private func loadRecommendations() {
        let ids = entries.map(\.id)
        let service = model.service
        let work = Task.detached(priority: .userInitiated) { Recommendation.ranked(ids, using: service) }
        lookup = work
        picker()
        Task { [weak self] in
            let rows = await work.value
            guard let self, !work.isCancelled else { return }
            self.lookup = nil
            self.candidates = rows
            if self.phase == .selecting { self.showMatches() }
        }
    }

    private func picker() {
        phase = .selecting
        changes.removeAll()
        excluded = []
        manual = false
        unsupported = 0
        currentIcon.image = entries.count == 1 ? entries.first?.app.map(AppArtwork.icon) : nil
        placeTitle(showIcon: currentIcon.image != nil)
        if let info {
            heading.stringValue = info.url.lastPathComponent
            let actual = info.actual.map(displayName) ?? L10n.text("None")
            note.stringValue =
                info.entry.id.raw + "\n"
                + L10n.text("This file uses %@. Default for this type: %@.", actual, info.entry.appName)
            if !sameApp(info.actual, info.entry.app) {
                note.stringValue += "\n" + L10n.text("An individual file setting may still apply.")
            }
        } else if entries.count == 1, let row = entries.first {
            heading.stringValue = row.title
            let identifier = row.group == .links ? row.suffixes : row.suffixes + "   ·   " + row.id.raw
            note.stringValue = identifier + "\n" + L10n.text("Current app  ") + row.appName
            let names = row.dotfileNames
            if !names.isEmpty {
                note.stringValue +=
                    "\n" + L10n.text("For %@, use Get Info (⌘I) in Finder.", names.joined(separator: ", "))
            }
        } else {
            heading.stringValue = L10n.text("Change %ld defaults", entries.count)
            note.stringValue = L10n.text("Sorted by coverage. Select an app to review individual changes.")
            if entries.count <= 5 && entries.allSatisfy({ $0.group == .links }) {
                let names = entries.map(\.suffixes).joined(separator: "   ")
                note.stringValue = names + "\n" + L10n.text("Review individual changes after choosing an app.")
                note.toolTip = names
            }
        }
        search.isHidden = false
        list.frame = NSRect(x: 12, y: 60, width: 546, height: 272)
        other.title = L10n.text("Other App…")
        all.isHidden = true
        applyButton.isHidden = true
        cancel.frame = applyButton.frame
        showMatches()
        list.scrollToStart()
        makeFirstResponder(search)
    }

    func controlTextDidChange(_ obj: Notification) { if phase == .selecting { showMatches() } }

    private func showMatches() {
        let filtered = candidates.filter {
            search.stringValue.isEmpty || $0.name.localizedCaseInsensitiveContains(search.stringValue)
        }
        list.items = filtered.map { app in
            let active = entries.allSatisfy { !app.supported.contains($0.id) || sameApp($0.app, app.id) }
            let coverage = L10n.text("%ld / %ld supported", app.supported.count, entries.count)
            return ListItem(
                title: app.name, detail: entries.count > 1 ? coverage : "",
                trailing: active ? L10n.text("Current") : "›", app: app.id, enabled: !active
            ) { [weak self] in
                guard let self else { return }
                self.unsupported = self.entries.count - app.supported.count
                self.changes = app.plan(self.entries)
                self.preview()
            }
        }
        empty.stringValue = lookup == nil ? L10n.text("No matches. Choose another app.") : L10n.text("Loading…")
        empty.isHidden = !filtered.isEmpty
    }

    @objc private func otherAction() {
        guard phase == .selecting else {
            picker()
            return
        }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.beginSheetModal(for: self) { [weak self] result in
            guard let self, result == .OK, let url = panel.url else { return }
            self.manual = self.candidates.first { sameApp($0.id, url) }?.supported.count != self.entries.count
            self.changes = Updates.plan(self.entries, to: url)
            self.preview()
        }
    }

    private func placeTitle(showIcon: Bool) {
        currentIcon.isHidden = !showIcon
        let x: CGFloat = showIcon ? 76 : 23
        for field in [heading, note] {
            field.frame.origin.x = x
            field.frame.size.width = 547 - x
        }
    }

    private func appName(_ url: URL) -> String {
        if let cached = names[url] { return cached }
        let name = displayName(url)
        names[url] = name
        return name
    }

    private func preview() {
        let entering = phase == .selecting
        if entering { phase = .reviewing }
        let done = phase == .completed
        let running = phase == .applying || phase == .stopping
        placeTitle(showIcon: false)
        search.isHidden = true
        list.frame = NSRect(x: 12, y: 60, width: 546, height: note.frame.minY - 64)
        empty.isHidden = !changes.isEmpty
        empty.stringValue = L10n.text("Already set. No changes needed.")
        other.title = L10n.text("Back")
        other.isHidden = undo || restoring || running || done
        applyButton.isHidden = running || done
        applyButton.title = undo ? L10n.text("Undo Changes") : L10n.text("Apply Changes")
        cancel.frame =
            applyButton.isHidden
            ? NSRect(x: 378, y: 15, width: 177, height: 32) : NSRect(x: 312, y: 15, width: 100, height: 32)
        cancel.title = done ? L10n.text("Done") : running ? L10n.text("Stop After Current") : L10n.text("Cancel")
        cancel.isEnabled = true
        all.isHidden = changes.count < 2 || running || done
        updateSummary()
        list.items = changes.map { change in
            let old = change.before.map(appName) ?? L10n.text("None")
            let detail = old + "  →  " + appName(change.after) + "   ·   " + change.id.raw
            let skipped = excluded.contains(change.id) ? L10n.text("Excluded") : L10n.text("Skipped")
            let result = report?.results[change.id]?.message ?? (done ? skipped : "")
            let editable = !running && !done
            return ListItem(
                title: change.title + "   " + change.tags, detail: detail, trailing: result,
                app: change.after, checked: editable ? !excluded.contains(change.id) : nil, enabled: editable
            ) { [weak self] in
                guard let self, self.phase == .reviewing else { return }
                if !self.excluded.insert(change.id).inserted { self.excluded.remove(change.id) }
                self.preview()
            }
        }
        if entering { list.scrollToStart() }
    }

    private func updateSummary() {
        let count = changes.count - excluded.count
        applyButton.isEnabled = count > 0
        all.title = excluded.isEmpty ? L10n.text("Clear All") : L10n.text("Select All")
        if let report {
            heading.stringValue = L10n.text("%ld verified", report.verified)
            var details = [String]()
            if report.unchanged > 0 { details.append(L10n.text("%ld unchanged", report.unchanged)) }
            if report.conflicts > 0 { details.append(L10n.text("%ld conflicts", report.conflicts)) }
            if report.unverified > 0 { details.append(L10n.text("%ld unverified", report.unverified)) }
            if report.failures > 0 { details.append(L10n.text("%ld failed", report.failures)) }
            if report.pending > 0 { details.append(L10n.text("%ld skipped", report.pending)) }
            if !excluded.isEmpty { details.append(L10n.text("%ld excluded", excluded.count)) }
            note.stringValue = details.joined(separator: " · ")
        } else if phase == .applying || phase == .stopping {
            heading.stringValue = L10n.text("Processed %ld / %ld", processed, count)
            note.stringValue = L10n.text("Check for macOS confirmation dialogs.")
        } else {
            heading.stringValue =
                (undo ? L10n.text("Review Undo") : L10n.text("Review Changes")) + "   \(count) / \(changes.count)"
            var notes = [L10n.text("Applies to all files or links of these types. macOS may ask for each.")]
            if manual { notes.append(L10n.text("The selected app may not support every format.")) }
            if changes.contains(where: { $0.before == nil && !excluded.contains($0.id) }) {
                notes.append(L10n.text("Changes without a previous app cannot be undone."))
            }
            if !undo && entries.count > changes.count {
                notes.append(
                    L10n.text(
                        "Skipped %ld unsupported and %ld unchanged.", unsupported,
                        entries.count - changes.count - unsupported))
            }
            note.stringValue = notes.joined(separator: "\n")
        }
        note.toolTip = note.stringValue
    }

    @objc private func toggleAll() {
        excluded = excluded.isEmpty ? Set(changes.map(\.id)) : []
        preview()
    }

    @objc private func closeSheet() {
        if phase == .applying || phase == .stopping {
            phase = .stopping
            model.changes.stopAfterCurrent()
            cancel.title = L10n.text("Stopping…")
            cancel.isEnabled = false
            return
        }
        lookup?.cancel()
        replacement?.cancel()
        sheetParent?.endSheet(self)
    }

    @objc private func apply() {
        guard phase == .reviewing else { return }
        let plan = changes.filter { !excluded.contains($0.id) }
        guard
            let operation = model.changes.start(
                plan,
                progress: { [weak self] count in
                    self?.processed = count
                    self?.updateSummary()
                })
        else { return }
        if let replacement {
            replacement.removeFromSuperview()
            self.replacement = nil
            note.frame = NSRect(x: 23, y: heading.frame.minY - 72, width: 524, height: 66)
            heading.isHidden = false
            list.isHidden = false
        }
        phase = .applying
        preview()
        Task {
            let summary = await operation.value
            report = summary
            var verified = [Target: URL]()
            for change in plan where summary.results[change.id] == .verified {
                verified[change.id] = change.after
            }
            model.updateApplications(verified)
            model.refreshActiveView()
            phase = .completed
            preview()
        }
    }
}
