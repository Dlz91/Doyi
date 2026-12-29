import Foundation

// A replacement is a draft. Only checked rows with an explicit destination become changes.
struct ReplacementPlan: Sendable {
    struct Row: Sendable {
        let entry: Entry
        var options: [Recommendation]
        let suggestion: URL?
        var destination: URL?
        var included: Bool

        var protectedScheme: Bool {
            guard case .scheme(let name) = entry.id else { return false }
            return !ReplacementPlan.sharedSchemes.contains(name)
        }

        mutating func choose(_ app: URL?) {
            destination = app
            included = app != nil
        }
    }

    // Unknown and app-specific URL schemes stay with their owner.
    private static let sharedSchemes: Set<String> = [
        "http", "https", "mailto", "webcal", "webcals", "ftp", "ftps", "sftp", "ssh", "magnet",
        "sms", "tel", "news", "nntp", "irc", "ircs", "feed", "feeds", "rss", "vnc", "smb",
    ]

    private(set) var rows: [Row]
    private(set) var apps: [Recommendation]

    init(source: ApplicationGroup, defaults: [Entry], service: any HandlerService) {
        var seen = Set<Target>()
        let entries = source.entries.filter { sameApp($0.app, source.id) && seen.insert($0.id).inserted }
        let eligible = entries.filter { entry in
            if case .scheme(let name) = entry.id { return Self.sharedSchemes.contains(name) }
            return true
        }
        let candidates = Recommendation.ranked(eligible.map(\.id), using: service)
        var usage = [Group: [URL: Int]]()
        for entry in defaults {
            if let app = entry.app { usage[entry.group, default: [:]][app, default: 0] += 1 }
        }
        var roles = [URL: [Target: DocumentRoles.Role]]()
        var compatible = [Recommendation]()
        for candidate in candidates {
            if Task.isCancelled { break }
            guard !sameApp(candidate.id, source.id), service.installed(candidate.id) else { continue }
            let declarations = DocumentRoles(candidate.id)
            var app = candidate
            app.supported = []
            for entry in eligible where candidate.supported.contains(entry.id) {
                if case .type = entry.id {
                    guard let role = declarations.role(for: entry) else { continue }
                    roles[app.id, default: [:]][entry.id] = role
                }
                app.supported.insert(entry.id)
            }
            if !app.supported.isEmpty { compatible.append(app) }
        }
        compatible.sort(by: Recommendation.byCoverage)
        apps = compatible
        let web: Set<Target> = [.scheme("http"), .scheme("https")]
        rows = entries.map { entry in
            // A web browser's HTML documents should follow its web links, not a source editor.
            func priority(_ app: Recommendation) -> (Int, Int, Int) {
                let role = roles[app.id]?[entry.id] ?? .viewer
                let browser = entry.id == .type("public.html") && web.isSubset(of: app.supported)
                let existing = usage[entry.group]?[app.id] ?? 0
                return (browser ? 4 : role.rawValue, existing > 0 ? 1 : 0, app.supported.count)
            }
            let options = compatible.filter { $0.supported.contains(entry.id) }.sorted {
                priority($0) > priority($1)
            }
            // Alternate viewers (for example, import targets) remain available for an explicit choice.
            let suggested = options.first { roles[$0.id]?[entry.id] != .alternateViewer }
            return Row(
                entry: entry, options: options, suggestion: suggested?.id, destination: suggested?.id,
                included: suggested != nil)
        }
        rows.sort { $0.included && !$1.included }
    }

    // A manually located app may not be registered yet. Only accept explicit file declarations.
    mutating func include(_ url: URL) -> Bool {
        guard !sameApp(url, rows.first?.entry.app) else { return false }
        if apps.contains(where: { $0.id == url }) { return true }
        let declarations = DocumentRoles(url)
        let supported = Set(
            rows.compactMap { row -> Target? in
                guard case .type = row.entry.id, declarations.role(for: row.entry) != nil else { return nil }
                return row.entry.id
            })
        guard !supported.isEmpty else { return false }
        let app = Recommendation(id: url, name: displayName(url), supported: supported)
        apps.append(app)
        apps.sort(by: Recommendation.byCoverage)
        for i in rows.indices where supported.contains(rows[i].entry.id) { rows[i].options.append(app) }
        return true
    }

    mutating func assign(_ app: URL?) {
        for i in rows.indices {
            let target = app == nil ? rows[i].suggestion : rows[i].options.first { $0.id == app }?.id
            rows[i].choose(target)
        }
    }

    mutating func choose(_ app: URL, at index: Int) {
        guard rows[index].options.contains(where: { $0.id == app }) else { return }
        rows[index].choose(app)
    }

    mutating func toggle(_ index: Int) {
        if rows[index].destination != nil { rows[index].included.toggle() }
    }

    mutating func toggleAll() {
        let select = rows.contains { $0.destination != nil && !$0.included }
        for i in rows.indices { rows[i].included = select && rows[i].destination != nil }
    }

    var changes: [Change] {
        rows.compactMap { row in
            guard row.included, let app = row.destination else { return nil }
            let entry = row.entry
            return Change(id: entry.id, title: entry.title, tags: entry.suffixes, before: entry.app, after: app)
        }
    }
}

// A generic text or data handler can appear for hundreds of unrelated types.
// Require a matching type identifier or filename extension for a migration.
private struct DocumentRoles {
    enum Role: Int { case alternateViewer, viewer, alternateEditor, editor }
    private var roles = [String: Role]()

    init(_ app: URL) {
        let info = Bundle(url: app)?.infoDictionary
        for document in info?["CFBundleDocumentTypes"] as? [[String: Any]] ?? [] {
            let role = document["CFBundleTypeRole"] as? String
            let rank = document["LSHandlerRank"] as? String
            guard role != "None", rank != "None" else { continue }
            let editor = role == "Editor"
            let preference: Role =
                rank == "Alternate" ? (editor ? .alternateEditor : .alternateViewer) : (editor ? .editor : .viewer)
            let ids = document["LSItemContentTypes"] as? [String] ?? []
            let tags = document["CFBundleTypeExtensions"] as? [String] ?? []
            for key in ids + tags.map({ "." + $0 }) {
                let key = key.lowercased()
                if (roles[key]?.rawValue ?? -1) < preference.rawValue { roles[key] = preference }
            }
        }
    }

    func role(for entry: Entry) -> Role? {
        let keys = [entry.id.raw.lowercased()] + entry.tags.map { "." + $0 }
        return keys.compactMap { roles[$0] }.max { $0.rawValue < $1.rawValue }
    }
}
