import AppKit
import UniformTypeIdentifiers

enum RemovalFailure: Error {
    case unsafe, pending, backup, service, changed, restart, unverified

    var message: String {
        switch self {
        case .unsafe:
            L10n.text("The association could not be matched safely. Nothing was changed.")
        case .pending:
            L10n.text("macOS has not saved a matching association yet. Nothing was changed. Try again later.")
        case .backup:
            L10n.text("Doyi could not create or verify the backup. Nothing was changed.")
        case .service:
            L10n.text("Could not verify Launch Services for your account. Nothing was changed.")
        case .changed:
            L10n.text("The default app changed. Review it before trying again.")
        case .restart:
            L10n.text("Launch Services could not restart. The original settings were restored.")
        case .unverified:
            L10n.text(
                "The system may have changed. Doyi kept the manual entry. Review your default apps and the backup.")
        }
    }
}

struct RemovalResult: Sendable {
    let failure: RemovalFailure?
    let backup: URL?
}

struct RemovalEnvironment {
    let store: HandlerStore
    let process: () -> UserLaunchServices?
    let terminate: (UserLaunchServices) throws -> Void
    let current: (Target) -> URL?
    let fileApp: (URL) -> URL?
    var waitForSync: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }

    static func live() -> Self {
        Self(
            store: .current, process: UserLaunchServices.current, terminate: { try $0.terminate() },
            current: DefaultAppService().current, fileApp: { NSWorkspace.shared.urlForApplication(toOpen: $0) })
    }
}

struct AssociationRemoval: Sendable {
    let ext: String
    let id: Target
    let app: URL

    static func eligible(_ entry: Entry, manual: [String]) -> Bool {
        guard !entry.ambiguous, entry.variants.isEmpty, entry.tags.count == 1,
            let ext = entry.tags.first, manual.contains(ext), case .type = entry.id
        else { return false }
        return independent(ext, id: entry.id)
    }

    private static func independent(_ ext: String, id: Target) -> Bool {
        guard TypeCatalog.normalize(ext, scheme: false) == ext, !TypeCatalog.dotfileExtensions.contains(ext) else {
            return false
        }
        let types = TypeCatalog.fileTypes(for: ext)
        guard types.count == 1, let type = types.first, type.isDynamic, !type.isDeclared,
            type.conforms(to: .data), type.tags[.filenameExtension] == [ext], id == .type(type.identifier)
        else { return false }
        let all = UTType.types(tag: ext, tagClass: .filenameExtension, conformingTo: nil)
        return all.count == 1 && all.allSatisfy(\.isDynamic)
    }

    // Launch Services can report the new default before its LSHandlers row reaches disk.
    // Retry only missing state. Never retry a conflict, a write or a restart.
    private func synchronizedPlan(
        in env: RemovalEnvironment, file: URL, bundleID: String, process: UserLaunchServices
    ) async throws -> HandlerPreferences {
        for delay in [0, 200, 400, 800, 1600, 2000, 2000, 2000, 2000, 1000] {
            if delay > 0 { try await env.waitForSync(.milliseconds(delay)) }
            try Task.checkCancellation()
            guard env.process() == process else { throw RemovalFailure.service }
            guard sameApp(app, env.current(id)) else { throw RemovalFailure.changed }
            guard let handler = env.fileApp(file) else { continue }
            guard sameApp(app, handler) else { throw RemovalFailure.changed }
            do {
                let data = try Data(contentsOf: env.store.file)
                return try HandlerPreferences(data: data, removal: self, bundleID: bundleID)
            } catch RemovalFailure.pending {
                continue
            } catch CocoaError.fileReadNoSuchFile {
                continue
            }
        }
        throw RemovalFailure.pending
    }

    // Run off the main thread with the same exclusive writer as ordinary default changes.
    func perform(in env: RemovalEnvironment, backupLimit: Int = Preferences.defaultBackupLimit) async -> RemovalResult {
        var backup: URL?
        var written = false
        do {
            guard Self.independent(ext, id: id), let bundleID = Bundle(url: app)?.bundleIdentifier
            else { throw RemovalFailure.unsafe }
            guard let originalProcess = env.process() else { throw RemovalFailure.service }

            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: dir) }
            let file = dir.appendingPathComponent("sample." + ext)
            try Data().write(to: file, options: .withoutOverwriting)
            guard try file.resourceValues(forKeys: [.contentTypeKey]).contentType?.identifier == id.raw
            else { throw RemovalFailure.unsafe }

            let store = env.store
            let plan = try await synchronizedPlan(in: env, file: file, bundleID: bundleID, process: originalProcess)
            let before = plan.remaining.map(env.current)
            do {
                backup = try store.backup(plan.original, keeping: backupLimit)
            } catch {
                throw RemovalFailure.backup
            }
            guard env.process() == originalProcess else { throw RemovalFailure.service }
            guard sameApp(app, env.current(id)), sameApp(app, env.fileApp(file)),
                Self.independent(ext, id: id)
            else { throw RemovalFailure.changed }

            try Task.checkCancellation()
            try store.replace(plan.original, with: plan.edited)
            written = true
            guard try Data(contentsOf: store.file) == plan.edited else { throw RemovalFailure.unverified }
            do {
                try env.terminate(originalProcess)
            } catch {
                // Roll back only if no other writer touched the edited file.
                try store.replace(plan.edited, with: plan.original)
                guard try Data(contentsOf: store.file) == plan.original else { throw RemovalFailure.unverified }
                return RemovalResult(failure: .restart, backup: backup)
            }

            // A lookup lets launchd start the service on demand. A missing daemon is not a cleared default.
            for delay in [0.15, 0.3, 0.6, 1.0, 1.5, 2.0] {
                try await Task.sleep(for: .seconds(delay))
                let current = env.current(id)
                guard let next = env.process(), next != originalProcess,
                    current == nil, env.fileApp(file) == nil, plan.remaining.map(env.current) == before,
                    try file.resourceValues(forKeys: [.contentTypeKey]).contentType?.identifier == id.raw,
                    Self.independent(ext, id: id),
                    try plan.verify(Data(contentsOf: store.file)), env.process() == next
                else { continue }
                return RemovalResult(failure: nil, backup: backup)
            }
            throw RemovalFailure.unverified
        } catch {
            let failure = error as? RemovalFailure ?? .unsafe
            return RemovalResult(failure: written ? .unverified : failure, backup: backup)
        }
    }
}
