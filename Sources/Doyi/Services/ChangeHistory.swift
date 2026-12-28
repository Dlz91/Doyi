import Foundation
import Observation

struct Batch: Identifiable, Codable, Sendable {
    let id: UUID
    let time: Date
    let changes: [Change]
}

@Observable @MainActor
final class ChangeHistory {
    private let defaults: UserDefaults
    private static let key = "history"
    private static let limit = 50
    private(set) var batches: [Batch]

    init(defaults: UserDefaults) {
        self.defaults = defaults
        batches =
            defaults.data(forKey: Self.key).flatMap {
                try? JSONDecoder().decode([Batch].self, from: $0)
            } ?? []
    }

    func clear() {
        batches = []
        defaults.removeObject(forKey: Self.key)
    }

    // Preserve the existing on-disk schema. A stopped batch only contains verified writes.
    func record(_ verified: [Change]) {
        guard !verified.isEmpty else { return }
        let batch = Batch(id: UUID(), time: Date(), changes: verified)
        batches = [batch] + batches.prefix(Self.limit - 1)
        do {
            defaults.set(try JSONEncoder().encode(batches), forKey: Self.key)
        } catch {
            NSLog("Doyi could not save change history: %@", error.localizedDescription)
        }
    }
}
