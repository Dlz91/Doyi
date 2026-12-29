import AppKit

/// Portable settings only. File paths, login items and change history stay on this Mac.
struct DoyiConfiguration: Codable, Sendable {
    let version: Int
    let preferences: SavedPreferences
    var extensions: [String]
    var schemes: [String]
    var favorites: [String]
    var defaultApps: [String: String]

    @MainActor
    init(model: AssociationModel, preferences: Preferences) {
        version = 1
        self.preferences = SavedPreferences(preferences)
        extensions = model.extra
        schemes = model.schemes
        favorites = model.favoriteKeys
        defaultApps = [:]
    }

    struct SavedPreferences: Codable, Sendable {
        let language: Preferences.Language
        let theme: Preferences.Theme
        let showInMenuBar: Bool
        let automaticLightweight: Bool
        // Earlier v1 exports omit newer keys. Only an explicit value should replace the local setting.
        let experimentalFeatures: Bool?
        let backupLimit: Int?

        init(_ preferences: Preferences) {
            language = preferences.language
            theme = preferences.theme
            showInMenuBar = preferences.showInMenuBar
            automaticLightweight = preferences.automaticLightweight
            experimentalFeatures = preferences.experimentalFeatures
            backupLimit = preferences.backupLimit
        }

        func applying(to current: Preferences) -> Preferences {
            var restored = current
            restored.language = language
            restored.theme = theme
            restored.showInMenuBar = showInMenuBar
            restored.automaticLightweight = automaticLightweight
            if let experimentalFeatures { restored.experimentalFeatures = experimentalFeatures }
            if let backupLimit, Preferences.backupLimits.contains(backupLimit) { restored.backupLimit = backupLimit }
            return restored
        }
    }

    private var catalog: [Entry] {
        TypeCatalog.build(extra: extensions, schemes: schemes, discovered: .discover())
    }

    func export(to url: URL, service: any HandlerService) throws {
        // The main window may only have loaded favorites, or may not exist yet.
        var snapshot = self
        var identifiers = [URL: String]()
        for row in catalog {
            try Task.checkCancellation()
            guard let app = service.current(row.id),
                let id = identifiers[app] ?? Bundle(url: app)?.bundleIdentifier, !id.isEmpty
            else { continue }
            identifiers[app] = id
            snapshot.defaultApps[row.id.key] = id
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(snapshot)
        try Task.checkCancellation()
        try data.write(to: url, options: .atomic)
    }

    struct Import: Sendable {
        let configuration: DoyiConfiguration
        let changes: [Change]
        let skipped: Int
    }

    static func read(from url: URL, service: any HandlerService) throws -> Import {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let limit = 4 * 1024 * 1024
        guard let data = try file.read(upToCount: limit + 1), data.count <= limit,
            var configuration = try? JSONDecoder().decode(Self.self, from: data),
            configuration.version == 1,
            configuration.extensions.count + configuration.schemes.count <= 10000,
            configuration.extensions.allSatisfy({ TypeCatalog.normalize($0, scheme: false) == $0 }),
            configuration.schemes.allSatisfy({ TypeCatalog.normalize($0, scheme: true) == $0 }),
            configuration.defaultApps.values.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 255 && !$0.contains("/") })
        else { throw CocoaError(.fileReadCorruptFile) }

        func unique(_ items: [String]) -> [String] {
            var seen = Set<String>()
            return items.filter { seen.insert($0).inserted }
        }
        configuration.extensions = unique(configuration.extensions)
        configuration.schemes = unique(configuration.schemes)
        configuration.extensions.removeAll { TypeCatalog.fileTypes(for: $0).isEmpty }
        let rows = configuration.catalog
        let known = Set(rows.map { $0.id.key })
        configuration.favorites = unique(configuration.favorites.filter(known.contains))

        // Resolve only local types and installed apps. Never trust a path or title from the file.
        var apps = [String: URL]()
        var changes = [Change]()
        var skipped = configuration.defaultApps.count
        for row in rows {
            try Task.checkCancellation()
            guard let id = configuration.defaultApps[row.id.key],
                let app = apps[id] ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
                service.installed(app), Bundle(url: app)?.bundleIdentifier == id
            else { continue }
            apps[id] = app
            skipped -= 1
            let current = service.current(row.id)
            if sameApp(current, app) || current.flatMap({ Bundle(url: $0)?.bundleIdentifier }) == id { continue }
            changes.append(Change(id: row.id, title: row.title, tags: row.suffixes, before: current, after: app))
        }
        return Import(configuration: configuration, changes: changes, skipped: skipped)
    }
}
