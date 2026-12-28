import Foundation

struct Change: Identifiable, Codable, Sendable {
    let id: Target
    let title: String
    let tags: String
    let before: URL?
    let after: URL

    var reverse: Change? {
        guard let before else { return nil }
        return Change(id: id, title: title, tags: tags, before: after, after: before)
    }
}

enum ResultState: Equatable, Sendable {
    case verified, unchanged, conflict, missing
    case failed(String)
    case unverified

    var message: String {
        switch self {
        case .verified: L10n.text("Verified")
        case .unchanged: L10n.text("Already set")
        case .conflict: L10n.text("Default changed elsewhere, skipped")
        case .missing: L10n.text("App unavailable")
        case .failed(let reason): reason
        case .unverified: L10n.text("Not verified. Refresh to check.")
        }
    }
}

enum Updates {
    static func plan(_ entries: [Entry], to app: URL) -> [Change] {
        var seen = Set<Target>()
        return entries.compactMap { item in
            guard seen.insert(item.id).inserted, !sameApp(item.app, app) else { return nil }
            return Change(id: item.id, title: item.title, tags: item.suffixes, before: item.app, after: app)
        }
    }

    static func perform(_ change: Change, using service: any HandlerService) async -> ResultState {
        let current = service.current(change.id)
        guard !sameApp(current, change.after) else { return .unchanged }
        guard sameApp(current, change.before) else { return .conflict }
        guard service.installed(change.after) else { return .missing }
        do {
            try await service.set(change.id, to: change.after)
        } catch {
            return .failed(error.localizedDescription)
        }
        for delay in [0, 120, 400, 750] {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            if sameApp(service.current(change.id), change.after) { return .verified }
        }
        return .unverified
    }
}
