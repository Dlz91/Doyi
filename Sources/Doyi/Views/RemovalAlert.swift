import AppKit

extension AssociationRemoval {
    @MainActor
    func confirmation() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.text("Clear the default app for %@?", "." + ext)
        alert.informativeText = L10n.text(
            "Experimental · Doyi will back up your associations, clear %@ as the default and remove this entry from Doyi.\n\nThis restarts Launch Services for your account. Opening files may be interrupted briefly. You cannot undo this from History.",
            displayName(app))
        alert.addButton(withTitle: L10n.text("Cancel")).keyEquivalent = "\r"
        alert.addButton(withTitle: L10n.text("Clear and Remove")).hasDestructiveAction = true
        return alert
    }

    @MainActor
    func confirm(in window: NSWindow, model: AssociationModel) async {
        guard model.changes.experimentalFeatures, window.attachedSheet == nil,
            await confirmation().beginSheetModal(for: window) == .alertSecondButtonReturn,
            model.extra.contains(ext), let entry = model.rows.first(where: { $0.id == id }),
            Self.eligible(entry, manual: model.extra), sameApp(entry.app, app),
            let task = model.changes.startRemoval(self)
        else { return }

        let progress = NSAlert()
        progress.messageText = L10n.text("Clearing the default for %@…", "." + ext)
        progress.informativeText = L10n.text(
            "Waiting for macOS to save the association, then backing up and checking your other defaults.")
        progress.addButton(withTitle: L10n.text("Done")).isEnabled = false
        progress.beginSheetModal(for: window, completionHandler: { _ in })
        let result = await task.value
        window.endSheet(progress.window)
        let alert = NSAlert()
        if let failure = result.failure {
            model.refresh()
            alert.alertStyle = .warning
            alert.messageText = L10n.text("Could not confirm removal for %@", "." + ext)
            alert.informativeText = failure.message
        } else {
            model.removeCustom(ext, scheme: false)
            alert.messageText = L10n.text("Default cleared for %@", "." + ext)
            alert.informativeText = L10n.text("The manual entry was removed. Other saved associations were verified.")
        }
        alert.addButton(withTitle: L10n.text("Done"))
        if result.backup != nil { alert.addButton(withTitle: L10n.text("Show Backup")) }
        if await alert.beginSheetModal(for: window) == .alertSecondButtonReturn, let backup = result.backup {
            NSWorkspace.shared.activateFileViewerSelecting([backup])
        }
    }
}
