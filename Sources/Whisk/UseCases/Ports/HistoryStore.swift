import Foundation

/// Failure surfaced by a history store adapter.
enum HistoryStoreError: Error, Equatable {
    case unreadable(String)
    case unwritable(String)
}

protocol HistoryStore {
    var persistsBlobsExternally: Bool { get }
    func load() throws -> [ClipboardItem]
    func save(_ items: [ClipboardItem]) throws
    func save(_ items: [ClipboardItem], retaining retainedIDs: Set<UUID>) throws
    func loadImageData(for id: UUID) throws -> Data?
    func loadThumbnailData(for id: UUID) throws -> Data?
    func saveThumbnailData(_ data: Data, for id: UUID) throws
    func imageIDsMissingThumbnails() throws -> [UUID]
    func loadRTFData(for id: UUID) throws -> Data?
}

extension HistoryStore {
    var persistsBlobsExternally: Bool { false }
    func save(_ items: [ClipboardItem], retaining retainedIDs: Set<UUID>) throws { try save(items) }
    func loadImageData(for id: UUID) throws -> Data? { nil }
    func loadThumbnailData(for id: UUID) throws -> Data? { nil }
    func saveThumbnailData(_ data: Data, for id: UUID) throws {}
    func imageIDsMissingThumbnails() throws -> [UUID] { [] }
    func loadRTFData(for id: UUID) throws -> Data? { nil }
}
