import Foundation

/// Removes an item and persists the result.
struct DeleteItem<Store: HistoryStore> {
    private let store: Store

    init(store: Store) {
        self.store = store
    }

    func callAsFunction(_ id: UUID, in history: History, retaining retainedIDs: Set<UUID> = []) throws -> History {
        let next = history.deleting(id)
        try store.save(next.items, retaining: retainedIDs)
        return next
    }
}
