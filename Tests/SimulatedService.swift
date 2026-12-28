import AppKit
import UniformTypeIdentifiers

// All writes here target an in-memory store. The live service is used only for lookup.
final class SimulatedService: HandlerService, @unchecked Sendable {
    private let lock = NSLock()
    private var values = [Target: URL]()
    private var writes = 0
    let unavailable = URL(fileURLWithPath: "/Fake/Missing.app")
    let rejected = URL(fileURLWithPath: "/Fake/Declined.app")
    let ignored = URL(fileURLWithPath: "/Fake/Ignored.app")
    var calls: Int { lock.withLock { writes } }

    func installed(_ app: URL) -> Bool { app != unavailable }
    func current(_ id: Target) -> URL? { lock.withLock { values[id] } }
    func candidates(_ id: Target) -> [URL] {
        let editor = URL(fileURLWithPath: "/Fake/Editor.app")
        return id == .type("public.jpeg") ? [editor, editor, ignored] : [editor]
    }
    func seed(_ id: Target, _ app: URL) { lock.withLock { values[id] = app } }
    func set(_ id: Target, to app: URL) async throws {
        try lock.withLock {
            writes += 1
            if app == rejected { throw CocoaError(.userCancelled) }
            if app != ignored { values[id] = app }
        }
    }
}
