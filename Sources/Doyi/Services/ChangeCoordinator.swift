import Foundation

struct ChangeReport: Sendable {
    let results: [Target: ResultState]
    let pending: Int
    private(set) var verified = 0
    private(set) var unchanged = 0
    private(set) var conflicts = 0
    private(set) var unverified = 0
    private(set) var failures = 0

    init(plan: [Change], results: [Target: ResultState]) {
        self.results = results
        pending = plan.count - results.count
        for state in results.values {
            switch state {
            case .verified: verified += 1
            case .unchanged: unchanged += 1
            case .conflict: conflicts += 1
            case .missing, .failed: failures += 1
            case .unverified: unverified += 1
            }
        }
    }
}

/// The window and menu share one writer. Reserve it synchronously so a quit or
/// another click cannot slip between confirmation and the first async write.
@MainActor
final class ChangeCoordinator {
    private enum State { case idle, applying, stopping }
    private var state: State = .idle
    private let service: any HandlerService
    private let defaults: UserDefaults
    let history: ChangeHistory
    var experimentalFeatures: Bool { Preferences(defaults: defaults).experimentalFeatures }
    var isBusy: Bool { state != .idle }

    init(service: any HandlerService, defaults: UserDefaults) {
        self.service = service
        self.defaults = defaults
        history = ChangeHistory(defaults: defaults)
    }

    func stopAfterCurrent() {
        if isBusy { state = .stopping }
    }

    func startRemoval(_ removal: AssociationRemoval) -> Task<RemovalResult, Never>? {
        let preferences = Preferences(defaults: defaults)
        guard preferences.experimentalFeatures, !isBusy, service is DefaultAppService else { return nil }
        state = .applying
        return Task {
            defer { state = .idle }
            return await Task.detached(priority: .userInitiated) {
                await removal.perform(in: .live(), backupLimit: preferences.backupLimit)
            }.value
        }
    }

    func start(_ plan: [Change], progress: @escaping (Int) -> Void = { _ in }) -> Task<ChangeReport, Never>? {
        guard !isBusy, !plan.isEmpty else { return nil }
        state = .applying
        return Task {
            defer { state = .idle }
            var results = [Target: ResultState]()
            for change in plan {
                guard state == .applying else { break }
                results[change.id] = await Updates.perform(change, using: service)
                progress(results.count)
            }
            history.record(plan.filter { results[$0.id] == .verified })
            return ChangeReport(plan: plan, results: results)
        }
    }
}
