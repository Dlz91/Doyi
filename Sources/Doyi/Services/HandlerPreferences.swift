import Foundation

/// Only a single explicit, all-roles association may be removed. Unknown layouts fail closed.
struct HandlerPreferences {
    typealias Row = [String: Any]
    let original: Data
    let edited: Data
    let remaining: [Target]

    init(data: Data, removal: AssociationRemoval, bundleID: String) throws {
        let invalid = RemovalFailure.unsafe
        var format = PropertyListSerialization.PropertyListFormat.binary
        guard var root = try PropertyListSerialization.propertyList(from: data, format: &format) as? Row,
            var handlers = root["LSHandlers"] as? [Row]
        else { throw invalid }
        let indices = handlers.indices.filter { index in
            let row = handlers[index]
            let tag = (row["LSHandlerContentTag"] as? String)?.lowercased()
            let type = (row["LSHandlerContentType"] as? String)?.lowercased()
            return tag == removal.ext || tag == "." + removal.ext || type == removal.id.raw.lowercased()
        }
        guard !indices.isEmpty else { throw RemovalFailure.pending }
        guard indices.count == 1, let index = indices.first else { throw invalid }
        let row = handlers.remove(at: index)
        let keys: Set<String> = [
            "LSHandlerContentTag", "LSHandlerContentTagClass", "LSHandlerRoleAll",
            "LSHandlerModificationDate", "LSHandlerPreferredVersions",
        ]
        guard keys.isSuperset(of: row.keys),
            (row["LSHandlerContentTag"] as? String)?.lowercased() == removal.ext,
            row["LSHandlerContentTagClass"] as? String == "public.filename-extension",
            (row["LSHandlerRoleAll"] as? String)?.lowercased() == bundleID.lowercased()
        else { throw invalid }

        remaining = try handlers.map { item in
            if let scheme = item["LSHandlerURLScheme"] as? String { return .scheme(scheme) }
            if let type = item["LSHandlerContentType"] as? String { return .type(type) }
            if let tag = item["LSHandlerContentTag"] as? String,
                item["LSHandlerContentTagClass"] as? String == "public.filename-extension",
                let type = TypeCatalog.fileTypes(for: tag).first
            {
                guard type.identifier != removal.id.raw else { throw invalid }
                return .type(type.identifier)
            }
            throw invalid
        }
        root["LSHandlers"] = handlers
        original = data
        edited = try PropertyListSerialization.data(fromPropertyList: root, format: format, options: 0)
        guard try Self.matches(edited, root) else { throw invalid }
    }

    private static func matches(_ data: Data, _ root: Row) throws -> Bool {
        let decoded = try PropertyListSerialization.propertyList(from: data, format: nil)
        return (decoded as? NSDictionary)?.isEqual(to: root) == true
    }

    func verify(_ data: Data) throws -> Bool {
        if data == edited { return true }
        guard let expected = try PropertyListSerialization.propertyList(from: edited, format: nil) as? Row else {
            return false
        }
        return try Self.matches(data, expected)
    }
}

/// Stores backups outside the preferences domain. Never restore a whole domain over a newer edit.
struct HandlerStore: Sendable {
    let file: URL
    let backups: URL

    static var current: Self {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return Self(
            file: home.appendingPathComponent(
                "Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"),
            backups: home.appendingPathComponent("Library/Application Support/Doyi/Backups"))
    }

    func backup(_ data: Data, keeping limit: Int) throws -> URL {
        let fm = FileManager.default
        guard backups.resolvingSymlinksInPath().path == backups.standardizedFileURL.path else {
            throw RemovalFailure.unsafe
        }
        let folder = backups.appendingPathComponent("association-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let url = folder.appendingPathComponent(file.lastPathComponent)
        try data.write(to: url, options: .withoutOverwriting)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        let handle = try FileHandle(forWritingTo: url)
        try handle.synchronize()
        try handle.close()
        guard try Data(contentsOf: url) == data else { throw RemovalFailure.unsafe }
        pruneBackups(keeping: limit, newest: folder)
        return url
    }

    // Only rotate Doyi's own single-file backups. A cleanup failure must not invalidate a verified backup.
    private func pruneBackups(keeping limit: Int, newest: URL) {
        let fm = FileManager.default
        guard Preferences.backupLimits.contains(limit),
            let names = try? fm.contentsOfDirectory(atPath: backups.path), names.count > limit
        else { return }

        let filename = file.lastPathComponent
        var previous: [(folder: URL, created: Date)] = []
        for name in names where name != newest.lastPathComponent {
            guard name.hasPrefix("association-"),
                let id = UUID(uuidString: String(name.dropFirst("association-".count))),
                name == "association-" + id.uuidString
            else { continue }
            let folder = backups.appendingPathComponent(name, isDirectory: true)
            let snapshot = folder.appendingPathComponent(filename)
            guard let dir = try? fm.attributesOfItem(atPath: folder.path),
                dir[.type] as? FileAttributeType == .typeDirectory,
                dir[.ownerAccountID] as? UInt32 == getuid(),
                (try? fm.contentsOfDirectory(atPath: folder.path)) == [filename],
                let info = try? fm.attributesOfItem(atPath: snapshot.path),
                info[.type] as? FileAttributeType == .typeRegular,
                info[.ownerAccountID] as? UInt32 == getuid(),
                info[.referenceCount] as? Int == 1,
                let created = info[.creationDate] as? Date
            else { continue }
            previous.append((folder, created))
        }

        previous.sort { $0.created > $1.created }
        for item in previous.dropFirst(limit - 1) {
            let fd = open(item.folder.path, O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            // Never recursively delete a directory, even if its contents change during cleanup.
            if unlinkat(fd, filename, 0) == 0 { rmdir(item.folder.path) }
        }
    }

    func replace(_ expected: Data, with replacement: Data) throws {
        let fm = FileManager.default
        let attributes = try fm.attributesOfItem(atPath: file.path)
        guard file.resolvingSymlinksInPath() == file.standardizedFileURL,
            attributes[.type] as? FileAttributeType == .typeRegular,
            attributes[.ownerAccountID] as? UInt32 == getuid(),
            attributes[.referenceCount] as? Int == 1,
            let permissions = attributes[.posixPermissions] as? Int, permissions & 0o022 == 0
        else { throw RemovalFailure.unsafe }

        let stage = file.deletingLastPathComponent().appendingPathComponent(".doyi-" + UUID().uuidString)
        // Copy the file first to preserve macOS metadata, including ACLs and provenance.
        try fm.copyItem(at: file, to: stage)
        defer { try? fm.removeItem(at: stage) }
        let fd = open(stage.path, O_WRONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw RemovalFailure.unsafe }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: replacement)
        try handle.synchronize()
        try handle.close()
        let staged = try fm.attributesOfItem(atPath: stage.path)
        guard staged[.posixPermissions] as? Int == permissions,
            staged[.groupOwnerAccountID] as? Int == attributes[.groupOwnerAccountID] as? Int,
            try Data(contentsOf: stage) == replacement, try Data(contentsOf: file) == expected,
            rename(stage.path, file.path) == 0
        else { throw RemovalFailure.unsafe }
    }
}
