import Foundation

/// Flips an item's pin and persists the result.
struct TogglePin<Store: HistoryStore> {
    private let store: Store

    init(store: Store) {
        self.store = store
    }

    func callAsFunction(_ id: UUID, in history: History, retaining retainedIDs: Set<UUID> = []) throws -> History {
        let next = history.togglingPin(id)
        try store.save(next.items, retaining: retainedIDs)
        return next
    }
}
