import Foundation

/// Type-erased history store: the composition root picks a gateway at
/// launch without changing the controller's type.
struct AnyHistoryStore: HistoryStore {
    private let loadItems: () throws -> [ClipboardItem]
    private let saveItems: ([ClipboardItem], Set<UUID>) throws -> Void
    private let imageData: (UUID) throws -> Data?
    private let thumbnailData: (UUID) throws -> Data?
    private let saveThumbnail: (Data, UUID) throws -> Void
    private let missingThumbnails: () throws -> [UUID]
    private let rtfData: (UUID) throws -> Data?
    let persistsBlobsExternally: Bool

    init<Store: HistoryStore>(_ store: Store, initialItems: [ClipboardItem]? = nil) {
        let cache = InitialHistory(items: initialItems)
        persistsBlobsExternally = store.persistsBlobsExternally
        imageData = { try store.loadImageData(for: $0) }
        thumbnailData = { try store.loadThumbnailData(for: $0) }
        saveThumbnail = { try store.saveThumbnailData($0, for: $1) }
        missingThumbnails = { try store.imageIDsMissingThumbnails() }
        rtfData = { try store.loadRTFData(for: $0) }
        loadItems = {
            if let items = cache.items {
                cache.items = nil
                return items
            }
            return try store.load()
        }
        saveItems = { items, retainedIDs in
            try store.save(items, retaining: retainedIDs)
            cache.items = nil
        }
    }

    func load() throws -> [ClipboardItem] { try loadItems() }

    func save(_ items: [ClipboardItem]) throws { try saveItems(items, []) }
    func save(_ items: [ClipboardItem], retaining retainedIDs: Set<UUID>) throws { try saveItems(items, retainedIDs) }
    func loadImageData(for id: UUID) throws -> Data? { try imageData(id) }
    func loadThumbnailData(for id: UUID) throws -> Data? { try thumbnailData(id) }
    func saveThumbnailData(_ data: Data, for id: UUID) throws { try saveThumbnail(data, id) }
    func imageIDsMissingThumbnails() throws -> [UUID] { try missingThumbnails() }
    func loadRTFData(for id: UUID) throws -> Data? { try rtfData(id) }
}

private final class InitialHistory {
    var items: [ClipboardItem]?

    init(items: [ClipboardItem]?) { self.items = items }
}

/// Opens the production history store without ever refusing to launch. A
/// database that will not open is set aside for inspection and a fresh
/// one takes its place; should that fail too, the session runs in memory.
enum HistoryStorage {
    static let databaseName = "history.sqlite"
    static let unreadableSuffix = ".unreadable"
    static let legacyIndexName = "history.json"
    static let retiredSuffix = ".migrated"

    /// Overrides the data directory, so a build under test runs beside an
    /// installed Whisk without the two writing the same database.
    static let directoryOverride = "WHISK_DATA_DIR"

    /// The trial always uses its own directory, even if an override is inherited.
    static func defaultDirectory(
        fileManager: FileManager = .default,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> URL {
        #if !WHISK_TRIAL
            if let override = environment[directoryOverride], !override.isEmpty {
                return URL(fileURLWithPath: override, isDirectory: true)
            }
        #endif
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        #if WHISK_TRIAL
            return base.appendingPathComponent(TrialLaunch.directory, isDirectory: true)
        #else
            return base.appendingPathComponent("Whisk", isDirectory: true)
        #endif
    }

    static func open(
        in directory: URL,
        fileManager: FileManager = .default,
        log: (String) -> Void = { NSLog("Whisk: %@", $0) }
    ) -> AnyHistoryStore {
        let databaseURL = directory.appendingPathComponent(databaseName)
        let store: AnyHistoryStore
        do {
            store = try openReadable(databaseURL)
        } catch {
            log("cannot read \(databaseName) — \(error); setting it aside")
            setAside(databaseURL, fileManager: fileManager)
            do {
                store = try openReadable(databaseURL)
            } catch {
                log("cannot create a fresh \(databaseName) — \(error); history will not be saved this session")
                return AnyHistoryStore(VolatileHistoryStore())
            }
        }
        importLegacyHistory(in: directory, into: store, fileManager: fileManager, log: log)
        return store
    }

    /// A database is trusted only once it has been read: one that opens
    /// but will not load — a drifted schema, a damaged page — would start
    /// the session empty and let the first save overwrite it.
    private static func openReadable(_ databaseURL: URL) throws -> AnyHistoryStore {
        let store = try SQLiteHistoryStore(databaseURL: databaseURL)
        let items = try store.load()
        return AnyHistoryStore(store, initialItems: items)
    }

    /// Imports the JSON history of earlier versions, merging it behind
    /// whatever the database already holds. The legacy files are retired
    /// only once the import is stored: a failed import leaves them in
    /// place, so the next launch tries again instead of starting empty.
    private static func importLegacyHistory(
        in directory: URL, into store: AnyHistoryStore, fileManager: FileManager, log: (String) -> Void
    ) {
        let legacyIndex = directory.appendingPathComponent(legacyIndexName)
        guard fileManager.fileExists(atPath: legacyIndex.path) else { return }
        do {
            let legacy = try LegacyJSONHistory(directory: directory, fileManager: fileManager).load()
            let current = try store.load()
            let known = Set(current.map(\.id))
            try store.save(current + legacy.filter { !known.contains($0.id) })
        } catch {
            log("legacy history not imported — \(error); it stays in place for the next launch")
            return
        }
        do {
            try fileManager.moveItem(
                at: legacyIndex, to: directory.appendingPathComponent(legacyIndexName + retiredSuffix))
            let blobs = directory.appendingPathComponent("blobs", isDirectory: true)
            if fileManager.fileExists(atPath: blobs.path) {
                try fileManager.removeItem(at: blobs)
            }
        } catch {
            log("legacy history imported but not retired — \(error)")
        }
    }

    // Best effort by design: a move that fails leaves the file where the
    // retry will trip over it again, and that failure is the one logged.
    private static func setAside(_ databaseURL: URL, fileManager: FileManager) {
        for sidecar in ["", "-wal", "-shm"] {
            let source = URL(fileURLWithPath: databaseURL.path + sidecar)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let destination = URL(fileURLWithPath: databaseURL.path + unreadableSuffix + sidecar)
            try? fileManager.removeItem(at: destination)
            try? fileManager.moveItem(at: source, to: destination)
        }
    }
}
