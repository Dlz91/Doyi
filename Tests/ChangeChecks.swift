import Foundation

extension Checks {
    @MainActor static func checkCoordinator() async {
        let domain = "DoyiChanges." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        let service = SimulatedService()
        let coordinator = ChangeCoordinator(service: service, defaults: prefs)
        let old = URL(fileURLWithPath: "/Fake/Old.app")
        let new = URL(fileURLWithPath: "/Fake/New.app")
        let plan = (0..<6).map { n in
            Change(id: .scheme("test-\(n)"), title: "Test", tags: "", before: old, after: new)
        }
        for item in plan { service.seed(item.id, old) }
        precondition(coordinator.start([]) == nil)
        let partial = coordinator.start(plan) { count in
            precondition(coordinator.isBusy && coordinator.history.batches.isEmpty)
            if count == 2 { coordinator.stopAfterCurrent() }
        }!
        precondition(coordinator.isBusy && coordinator.start(plan) == nil)
        let report = await partial.value
        precondition(!coordinator.isBusy && report.verified == 2 && report.pending == 4)
        precondition(service.calls == 2 && coordinator.history.batches.count == 1)
        let restored = ChangeHistory(defaults: prefs)
        precondition(restored.batches.first?.changes.map(\.id) == plan.prefix(2).map(\.id))
        service.seed(plan[2].id, service.unavailable)
        let missing = Change(id: plan[3].id, title: "", tags: "", before: old, after: service.unavailable)
        let ignored = Change(id: plan[4].id, title: "", tags: "", before: old, after: service.ignored)
        let rejected = Change(id: plan[5].id, title: "", tags: "", before: old, after: service.rejected)
        let mixed = await coordinator.start([plan[0], plan[2], missing, ignored, rejected])!.value
        precondition(mixed.verified == 0 && mixed.pending == 0 && mixed.unchanged == 1)
        precondition(mixed.conflicts == 1 && mixed.unverified == 1 && mixed.failures == 2)
        precondition(coordinator.history.batches.count == 1)
        let undo = await coordinator.start(restored.batches[0].changes.compactMap(\.reverse))!.value
        precondition(undo.verified == 2 && coordinator.history.batches.count == 2)
        precondition(service.current(plan[0].id) == old && service.current(plan[1].id) == old)
        for _ in 0..<51 { restored.record([plan[0]]) }
        precondition(ChangeHistory(defaults: prefs).batches.count == 50)
        print("PASS mutual exclusion, partial batch history, result totals, undo and history limit")
    }
}
