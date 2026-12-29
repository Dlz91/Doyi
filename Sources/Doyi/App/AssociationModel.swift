import AppKit
import Observation
import UniformTypeIdentifiers

@Observable @MainActor
final class AssociationModel {
    let service: any HandlerService
    private let defaults: UserDefaults
    private(set) var page: Page = .favorites
    var query = "" {
        didSet {
            if query != oldValue { selection = [] }
            if quickIndex && searching { refresh() }
        }
    }
    var selectedApp: URL? { didSet { selection = [] } }
    var selection = Set<Target>()

    var modal: Modal?
    var error: String?
    private(set) var rows: [Entry] = [] {
        didSet {
            // A refresh or a partial change can merge or split a selected scheme group.
            guard !selection.isEmpty, page == .category(.links), !searching else { return }
            let previous = SchemeCatalog.grouped(oldValue.filter { $0.group == .links })
            let selected = Set(previous.filter { selection.contains($0.id) }.flatMap(\.members).map(\.id))
            selection = Set(visible.filter { $0.members.allSatisfy { selected.contains($0.id) } }.map(\.id))
        }
    }
    private(set) var loading = false
    let changes: ChangeCoordinator
    var history: [Batch] { changes.history.batches }
    private var favorites: [String]?
    private var removedPins = Set<String>()
    private(set) var extra: [String]
    private(set) var schemes: [String]
    private var quickIndex = false
    private var expanding = false
    private var readTask: Task<Void, Never>?

    init(service: any HandlerService = DefaultAppService(), defaults: UserDefaults = .standard) {
        self.service = service
        self.defaults = defaults
        extra = defaults.stringArray(forKey: "extensions") ?? []
        schemes = defaults.stringArray(forKey: "schemes") ?? []
        favorites = defaults.stringArray(forKey: "favorites").map(Self.restoredFavorites)
        changes = ChangeCoordinator(service: service, defaults: defaults)
    }

    func navigate(to page: Page) {
        query = ""
        selectedApp = nil
        self.page = page
        if quickIndex && page != .favorites && page != .history { refresh() }
    }

    func toggleAll(in entries: [Entry]) {
        let ids = Set(entries.map(\.id))
        selection = ids.isSubset(of: selection) ? [] : ids
    }

    func choose(_ entries: [Entry], ids: Set<Target>) {
        let items = entries.filter { ids.contains($0.id) }.flatMap(\.members)
        if !items.isEmpty { modal = .choose(items) }
    }

    var searching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var noMatchesMessage: String {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if let ext = TypeCatalog.normalize(term, scheme: false), TypeCatalog.dotfileExtensions.contains(ext) {
            return L10n.text("For %@, use Get Info (⌘I) in Finder.", "." + ext)
        }
        if TypeCatalog.extensionPrefix(term) != nil {
            return L10n.text("No matching extension. Use + to add one or ⌘I in Finder for a single file.")
        }
        return L10n.text("No matches")
    }

    var favoriteEntries: [Entry] {
        let byKey = Dictionary(uniqueKeysWithValues: rows.map { ($0.id.key, $0) })
        return (favorites ?? []).compactMap { byKey[$0] }
    }

    // Restore only pinned types in a fresh menu-only process. No application scan.
    func menuFavorites(limit: Int) -> [Entry] {
        if !rows.isEmpty { return Array(favoriteEntries.prefix(limit)) }
        let popular = TypeCatalog.build(extra: [], schemes: [], quick: true)
        let keys = favorites ?? Self.initialFavorites(in: popular)
        let builtin = Dictionary(uniqueKeysWithValues: popular.map { ($0.id.key, $0) })
        return keys.prefix(limit).compactMap { key in
            if let entry = builtin[key] { return entry }
            if key.hasPrefix("scheme:") {
                let scheme = String(key.dropFirst(7))
                guard TypeCatalog.normalize(scheme, scheme: true) == scheme else { return nil }
                return Entry(id: .scheme(scheme), group: .links, title: SchemeCatalog.title(scheme), tags: [])
            }
            guard key.hasPrefix("type:"), let type = UTType(String(key.dropFirst(5))),
                TypeCatalog.allowed(type), let ext = type.preferredFilenameExtension
            else { return nil }
            return TypeCatalog.file(type, ext: ext)
        }
    }

    // Older versions pinned unconstrained dynamic identifiers. Resolve only
    // those pins, leaving verified change history and stored preferences intact.
    private static func restoredFavorites(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.compactMap { key in
            var resolved = key
            if key.hasPrefix("type:dyn."), let type = UTType(String(key.dropFirst(5))),
                !type.conforms(to: .data), let ext = type.preferredFilenameExtension,
                let file = TypeCatalog.fileTypes(for: ext).first, file.isDynamic
            {
                resolved = Target.type(file.identifier).key
            }
            return seen.insert(resolved).inserted ? resolved : nil
        }
    }

    private static func initialFavorites(in rows: [Entry]) -> [String] {
        TypeCatalog.popular.compactMap { tag in
            rows.first(where: { $0.tags.contains(tag) })?.id.key
        }.reduce(into: []) { list, key in
            if !list.contains(key) { list.append(key) }
        }
    }

    var lastSingleChange: Change? {
        guard let batch = history.first, batch.changes.count == 1 else { return nil }
        return batch.changes.first
    }

    func cancelLoad() {
        readTask?.cancel()
        readTask = nil
        loading = false
    }

    var visible: [Entry] {
        if expanding { return [] }
        if searching {
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return rows.filter { $0.matches(term) }
        }
        switch page {
        case .favorites: return favoriteEntries
        case .category(.links): return SchemeCatalog.grouped(rows.filter { $0.group == .links })
        case .category(let g): return rows.filter { $0.group == g }
        case .apps: return rows.filter { $0.app == selectedApp }
        case .files: return rows.filter { $0.group != .links }
        case .history: return []
        }
    }

    var groups: [ApplicationGroup] {
        var entriesByApp = [URL: [Entry]]()
        for entry in rows {
            if let url = entry.app { entriesByApp[url, default: []].append(entry) }
        }
        return entriesByApp.map { ApplicationGroup(id: $0.key, entries: $0.value, name: displayName($0.key)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func favorite(_ row: Entry) -> Bool { row.members.allSatisfy { favorites?.contains($0.id.key) == true } }

    func toggle(_ row: Entry) {
        let keys = row.members.map(\.id.key)
        if favorite(row) {
            favorites?.removeAll { keys.contains($0) }
            selection.remove(row.id)
        } else {
            for key in keys where favorites?.contains(key) != true { favorites?.append(key) }
        }
        defaults.set(favorites, forKey: "favorites")
    }

    // A new session only needs the built-in favorites until a wider view is requested.
    func loadInitial() {
        refresh(quick: favorites == nil && page == .favorites && !searching)
    }

    func refreshActiveView() { refresh(quick: quickIndex) }

    func refresh(quick: Bool = false) {
        expanding = expanding || (quickIndex && !quick)
        quickIndex = quick
        readTask?.cancel()
        loading = true
        let extra = extra
        let schemes = schemes
        let service = service
        readTask = Task {
            let job = Task.detached(priority: .userInitiated) {
                let discovered = quick ? AppDeclarations() : AppDeclarations.discover()
                var rows = TypeCatalog.build(extra: extra, schemes: schemes, discovered: discovered, quick: quick)
                var names = [URL: String]()
                for i in rows.indices {
                    if Task.isCancelled { break }
                    let id = rows[i].id
                    if let app = autoreleasepool(invoking: { service.current(id) }) {
                        rows[i].app = app
                        if names[app] == nil { names[app] = displayName(app) }
                        rows[i].localizedApp = names[app]
                    }
                }
                return rows
            }
            let result = await withTaskCancellationHandler {
                await job.value
            } onCancel: {
                job.cancel()
            }
            guard !Task.isCancelled else { return }
            if favorites == nil {
                favorites = Self.initialFavorites(in: result)
            }
            if !quick && !removedPins.isEmpty {
                // A built-in type or another alias may still provide the same favorite.
                removedPins.subtract(result.map { $0.id.key })
                if !removedPins.isEmpty {
                    favorites?.removeAll { removedPins.contains($0) }
                    defaults.set(favorites, forKey: "favorites")
                }
                removedPins.removeAll()
            }
            expanding = false
            rows = result
            selection.formIntersection(Set(visible.map(\.id)))
            loading = false
        }
    }

    func add(_ s: String, scheme: Bool) {
        if scheme {
            if !schemes.contains(s) { schemes.append(s) }
            defaults.set(schemes, forKey: "schemes")
            page = .category(.links)
        } else {
            guard !TypeCatalog.fileTypes(for: s).isEmpty else {
                error = L10n.text("Unsupported file type.")
                return
            }
            if !extra.contains(s) { extra.append(s) }
            defaults.set(extra, forKey: "extensions")
            page = .files
        }
        selectedApp = nil
        refresh()
        query = scheme ? s + ":" : "." + s
    }

    func removeCustom(_ value: String, scheme: Bool) {
        if scheme {
            guard schemes.contains(value) else { return }
            schemes.removeAll { $0 == value }
            defaults.set(schemes, forKey: "schemes")
        } else {
            guard extra.contains(value) else { return }
            extra.removeAll { $0 == value }
            defaults.set(extra, forKey: "extensions")
        }
        for row in favoriteEntries where scheme ? row.id == .scheme(value) : row.tags.contains(value) {
            removedPins.insert(row.id.key)
        }
        refresh()
    }

    var favoriteKeys: [String] {
        favorites ?? Self.initialFavorites(in: TypeCatalog.build(extra: [], schemes: [], quick: true))
    }

    func merge(_ configuration: DoyiConfiguration) {
        func combined(_ current: [String], _ incoming: [String]) -> [String] {
            var seen = Set(current)
            return current + incoming.filter { seen.insert($0).inserted }
        }
        extra = combined(extra, configuration.extensions)
        schemes = combined(schemes, configuration.schemes)
        favorites = combined(favoriteKeys, configuration.favorites)
        defaults.set(extra, forKey: "extensions")
        defaults.set(schemes, forKey: "schemes")
        defaults.set(favorites, forKey: "favorites")
        refresh()
    }

    func inspect(_ url: URL) {
        if url.isFileURL, !url.hasDirectoryPath, url.pathExtension.isEmpty, url.lastPathComponent.hasPrefix("."),
            (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true
        {
            error = L10n.text("For %@, use Get Info (⌘I) in Finder.", url.lastPathComponent)
        } else if let info = FileInfo(url: url, service: service) {
            modal = .inspect(info)
        } else {
            error = L10n.text("Choose a supported document.")
        }
    }

    func openFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.prompt = L10n.text("Inspect")
        if panel.runModal() == .OK, let url = panel.url { inspect(url) }
    }

    // Publish all updated rows together so grouped protocol selections are reconciled once.
    func updateApplications(_ verified: [Target: URL]) {
        guard !verified.isEmpty, !rows.isEmpty else { return }
        var updated = rows
        for i in updated.indices {
            if let app = verified[updated[i].id] { updated[i].app = app }
        }
        rows = updated
    }
}
