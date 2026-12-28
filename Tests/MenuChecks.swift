import AppKit
import UniformTypeIdentifiers

extension Checks {
    @MainActor static func checkMenu() async throws {
        let mock = SimulatedService()
        let old = URL(fileURLWithPath: "/Fake/A.app")
        let new = URL(fileURLWithPath: "/Fake/B.app")
        let third = URL(fileURLWithPath: "/Fake/C.app")
        let pdf = Entry(id: .type("com.adobe.pdf"), group: .documents, title: "PDF", tags: ["pdf"], app: new)
        let link = Entry(id: .scheme("mailto"), group: .links, title: "Email", tags: [], app: nil)
        let domain = "DoyiChecks." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let model = AssociationModel(service: mock, defaults: prefs)
        model.loadInitial()
        while model.loading { try await Task.sleep(for: .milliseconds(10)) }
        let favorites = model.visible.map(\.id)
        let status = MenuBar(service: mock)
        precondition(status.lightweight && model.lastSingleChange == nil)
        let fresh = AssociationModel(service: mock, defaults: prefs)
        precondition(fresh.menuFavorites(limit: 16).map(\.id) == favorites && fresh.rows.isEmpty)
        prefs.set([link.id.key, pdf.id.key, "invalid"], forKey: "favorites")
        let custom = AssociationModel(service: mock, defaults: prefs)
        precondition(custom.menuFavorites(limit: 16).map(\.id) == [link.id, pdf.id])
        prefs.removeObject(forKey: "favorites")
        var selectedAction: MenuBar.Action?
        status.perform = { selectedAction = $0 }
        status.favorites = { [pdf, link] }
        status.recent = { fresh.lastSingleChange }
        let beforeMenu = mock.calls
        mock.seed(pdf.id, third)
        let rootMenu = status.menu
        status.menuNeedsUpdate(rootMenu)
        let typeRows = rootMenu.items.filter { $0.representedObject is Entry }
        precondition(typeRows.count == 2 && typeRows[0].title.contains(displayName(third)))
        precondition(typeRows[1].title.hasPrefix("mailto:"))
        let candidates = typeRows[0].submenu!
        status.menuNeedsUpdate(candidates)
        precondition(candidates.items.contains { $0.state == .on && $0.title == displayName(third) })
        let editorIndex = candidates.items.firstIndex { $0.title.hasPrefix("Editor") }!
        candidates.performActionForItem(at: editorIndex)
        guard case .apply(let change, false) = selectedAction else { fatalError("No quick change") }
        precondition(change.id == pdf.id && change.before == third && mock.calls == beforeMenu)
        mock.seed(pdf.id, old)
        let stale = await fresh.changes.start([change])!.value.results[change.id]
        precondition(stale == .conflict && fresh.lastSingleChange == nil && mock.calls == beforeMenu)
        mock.seed(pdf.id, third)
        let result = await fresh.changes.start([change])!.value.results[change.id]
        precondition(result == .verified && mock.calls == beforeMenu + 1)
        status.menuNeedsUpdate(rootMenu)
        let restore = rootMenu.items.firstIndex {
            if case .apply(_, true) = $0.representedObject as? MenuBar.Action { return true }
            return false
        }!
        rootMenu.performActionForItem(at: restore)
        guard case .apply(let reverseChange, true) = selectedAction else { fatalError("No quick undo") }
        let undone = await fresh.changes.start([reverseChange])!.value.results[reverseChange.id]
        precondition(undone == .verified && mock.current(pdf.id) == third && fresh.rows.isEmpty)
        status.favorites = { [] }
        status.menuNeedsUpdate(rootMenu)
        precondition(rootMenu.items.allSatisfy { $0.submenu == nil })
        status.favorites = { Array(repeating: pdf, count: 30) }
        status.menuNeedsUpdate(rootMenu)
        let allRows = rootMenu.items + rootMenu.items.compactMap(\.submenu).flatMap(\.items)
        precondition(allRows.filter { $0.representedObject is Entry }.count == MenuBar.favoriteLimit)
        print("PASS cold menu favorites, simulated switch, conflict protection and undo without loading the window")
        print("PASS status menu routing, fresh handler lookup, favorite limits and empty state")
    }
}
