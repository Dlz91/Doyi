import AppKit
import UniformTypeIdentifiers

protocol HandlerService: Sendable {
    func current(_ id: Target) -> URL?
    func candidates(_ id: Target) -> [URL]
    func set(_ id: Target, to app: URL) async throws
    func installed(_ app: URL) -> Bool
}

struct DefaultAppService: HandlerService {
    func current(_ id: Target) -> URL? {
        if let url = id.schemeURL { return NSWorkspace.shared.urlForApplication(toOpen: url) }
        guard case .type(let name) = id, let type = UTType(name) else { return nil }
        return NSWorkspace.shared.urlForApplication(toOpen: type)
    }

    func candidates(_ id: Target) -> [URL] {
        if let url = id.schemeURL { return NSWorkspace.shared.urlsForApplications(toOpen: url) }
        guard case .type(let name) = id, let type = UTType(name) else { return [] }
        return NSWorkspace.shared.urlsForApplications(toOpen: type)
    }

    func installed(_ app: URL) -> Bool {
        app.isFileURL && app.pathExtension.lowercased() == "app" && FileManager.default.fileExists(atPath: app.path)
            && Bundle(url: app)?.executableURL != nil
    }

    func set(_ id: Target, to app: URL) async throws {
        switch id {
        case .type(let name):
            guard let type = UTType(name), TypeCatalog.allowed(type) else { throw CocoaError(.featureUnsupported) }
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpen: type)
        case .scheme(let scheme):
            guard TypeCatalog.normalize(scheme, scheme: true) == scheme else { throw CocoaError(.featureUnsupported) }
            try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: scheme)
        }
    }
}

func sameApp(_ lhs: URL?, _ rhs: URL?) -> Bool {
    lhs?.standardizedFileURL.path == rhs?.standardizedFileURL.path
}

struct FileInfo: Identifiable {
    let id = UUID()
    let url: URL
    let entry: Entry
    let actual: URL?

    init?(url: URL, service: any HandlerService) {
        guard url.isFileURL, let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType,
            TypeCatalog.allowed(type)
        else { return nil }
        self.url = url
        var row = TypeCatalog.file(type, ext: url.pathExtension.lowercased())
        if url.pathExtension.isEmpty { row.tags.removeAll(where: \.isEmpty) }
        row.app = service.current(row.id)
        entry = row
        actual = NSWorkspace.shared.urlForApplication(toOpen: url)
    }
}

struct Recommendation: Identifiable, Sendable {
    let id: URL
    let name: String
    var supported: Set<Target>

    static func ranked(_ ids: [Target], using service: any HandlerService) -> [Self] {
        var apps: [URL: Self] = [:]
        for id in ids {
            if Task.isCancelled { return [] }
            autoreleasepool {
                for app in service.candidates(id) {
                    apps[app, default: Self(id: app, name: displayName(app), supported: [])].supported.insert(id)
                }
            }
        }
        return apps.values.sorted(by: byCoverage)
    }

    static func byCoverage(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.supported.count != rhs.supported.count { return lhs.supported.count > rhs.supported.count }
        let order = lhs.name.localizedStandardCompare(rhs.name)
        return order == .orderedSame ? lhs.id.path < rhs.id.path : order == .orderedAscending
    }

    func plan(_ entries: [Entry]) -> [Change] {
        Updates.plan(entries.filter { supported.contains($0.id) }, to: id)
    }
}
