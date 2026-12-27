import AppKit
import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// SQLite-backed history store using the system library — no package
/// dependency. Payload data (including image and RTF blobs) is
/// inserted once per item; the small ordering table is rewritten on
/// each save, all inside one transaction. The JSON store rewrote every
/// blob on every copy, which stopped scaling with an unlimited history.
final class SQLiteHistoryStore: HistoryStore {
    private var db: OpaquePointer?
    private let lock = NSLock()
    private var readDB: OpaquePointer?
    private let readLock = NSLock()
    private var readImageStatement: OpaquePointer?
    private var readThumbnailStatement: OpaquePointer?
    private var readRTFStatement: OpaquePointer?
    private var cleanedOrphans = false
    private var knownContent: [UUID: ContentFingerprint]?
    private var lastSavedOrder: [OrderingEntry]?
    private let makeThumbnail: (Data) -> Data?
    let persistsBlobsExternally = true

    private struct ContentFingerprint: Equatable {
        let kind: String
        let text: String?
        let link: String?
        let files: String?
        let sourceName: String?
        let sourceBundle: String?
        let hasRTF: Bool
        let imageDigest: String?
        let imageByteCount: Int?

        init(_ item: ClipboardItem) {
            switch item.payload {
            case .text(let value):
                kind = "text"
                text = value
                link = nil
                files = nil
                imageDigest = nil
                imageByteCount = nil
            case .link(let value):
                kind = "link"
                text = nil
                link = value.absoluteString
                files = nil
                imageDigest = nil
                imageByteCount = nil
            case .image(let image):
                kind = "image"
                text = nil
                link = nil
                files = nil
                imageDigest = image.digest
                imageByteCount = image.byteCount
            case .fileReferences(let paths):
                kind = "files"
                text = nil
                link = nil
                if let data = try? JSONEncoder().encode(paths) {
                    files = String(decoding: data, as: UTF8.self)
                } else {
                    files = nil
                }
                imageDigest = nil
                imageByteCount = nil
            }
            sourceName = item.source?.name
            sourceBundle = item.source?.bundleID
            hasRTF = item.hasRTF
        }
    }

    private struct OrderingEntry: Equatable {
        let id: UUID
        let position: Int64
        let copiedAtMs: Int64
        let isPinned: Bool
    }

    private static let minIncrementalPosition: Int64 = -1_000_000_000
    private static let maxIncrementalOrderingDiff = 32

    static let thumbnailMaxDimension = 480
    static let thumbnailJPEGQuality: CGFloat = 0.80

    init(
        databaseURL: URL,
        makeThumbnail: @escaping (Data) -> Data? = { SQLiteHistoryStore.generateThumbnail(from: $0) }
    ) throws {
        self.makeThumbnail = makeThumbnail
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(databaseURL.path, &db) == SQLITE_OK else {
            throw HistoryStoreError.unwritable("cannot open \(databaseURL.lastPathComponent)")
        }
        // Another connection mid-write — a second Whisk, a backup tool —
        // makes a save wait its turn instead of failing on the spot.
        sqlite3_busy_timeout(db, 2_000)
        try execute("PRAGMA journal_mode=WAL")
        try execute("PRAGMA cache_size = -16000")
        try execute(
            """
            CREATE TABLE IF NOT EXISTS content (
                id TEXT PRIMARY KEY,
                kind TEXT NOT NULL,
                text TEXT,
                link TEXT,
                image BLOB,
                image_thumb BLOB,
                rtf BLOB,
                files TEXT,
                source_app TEXT,
                source_bundle TEXT
            )
            """)
        try execute(
            """
            CREATE TABLE IF NOT EXISTS ordering (
                id TEXT PRIMARY KEY,
                position INTEGER NOT NULL,
                copied_at_ms INTEGER NOT NULL,
                is_pinned INTEGER NOT NULL
            )
            """)
        try migrateMetadata()
        guard sqlite3_open_v2(databaseURL.path, &readDB, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw HistoryStoreError.unreadable("cannot open read-only \(databaseURL.lastPathComponent)")
        }
        sqlite3_busy_timeout(readDB, 2_000)
    }

    deinit {
        sqlite3_finalize(readImageStatement)
        sqlite3_finalize(readThumbnailStatement)
        sqlite3_finalize(readRTFStatement)
        // close_v2 never leaves a handle behind: should a statement still
        // be open, the connection is retired when the last one finalizes
        // instead of failing with SQLITE_BUSY and leaking.
        sqlite3_close_v2(readDB)
        sqlite3_close_v2(db)
    }

    func load() throws -> [ClipboardItem] {
        lock.lock()
        defer { lock.unlock() }
        if !cleanedOrphans {
            try execute("DELETE FROM content WHERE id NOT IN (SELECT id FROM ordering)")
            cleanedOrphans = true
        }
        let sql = """
            SELECT c.id, c.kind, c.text, c.link, c.image_sha256, c.image_bytes, c.has_rtf, c.files, c.source_app, c.source_bundle,
                   o.copied_at_ms, o.is_pinned, o.position
            FROM ordering o JOIN content c ON c.id = o.id
            ORDER BY o.position ASC
            """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw HistoryStoreError.unreadable(lastMessage())
        }
        defer { sqlite3_finalize(statement) }
        var items: [ClipboardItem] = []
        var loadedContent: [UUID: ContentFingerprint] = [:]
        var loadedOrder: [OrderingEntry] = []
        var skippedUnknownRow = false
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            if let item = item(from: statement) {
                items.append(item)
                loadedContent[item.id] = ContentFingerprint(item)
                loadedOrder.append(
                    OrderingEntry(
                        id: item.id,
                        position: sqlite3_column_int64(statement, 12),
                        copiedAtMs: sqlite3_column_int64(statement, 10),
                        isPinned: sqlite3_column_int64(statement, 11) == 1
                    ))
            } else {
                skippedUnknownRow = true
            }
            status = sqlite3_step(statement)
        }
        // A scan cut short by an error — a schema that changed underneath,
        // a damaged page — must not pass for a shorter history: the next
        // save would persist the loss.
        guard status == SQLITE_DONE else {
            throw HistoryStoreError.unreadable(lastMessage())
        }
        if var existing = knownContent {
            for (id, fp) in loadedContent {
                existing[id] = fp
            }
            knownContent = existing
        } else {
            knownContent = loadedContent
        }
        lastSavedOrder = skippedUnknownRow ? nil : loadedOrder
        return items
    }

    func save(_ items: [ClipboardItem]) throws { try save(items, retaining: []) }

    func save(_ items: [ClipboardItem], retaining retainedIDs: Set<UUID>) throws {
        lock.lock()
        defer { lock.unlock() }
        try execute("BEGIN IMMEDIATE")
        do {
            let itemFingerprints = try insertMissingContent(items)
            let nextOrder = try syncOrdering(items)

            let currentIDs = Set(items.map(\.id))
            let needsOrphanCleanup: Bool
            if let known = knownContent {
                needsOrphanCleanup = known.keys.contains { !currentIDs.contains($0) && !retainedIDs.contains($0) }
            } else {
                needsOrphanCleanup = true
            }

            if needsOrphanCleanup {
                try execute("CREATE TEMP TABLE IF NOT EXISTS retained_ids (id TEXT PRIMARY KEY)")
                try execute("DELETE FROM retained_ids")
                var retained: OpaquePointer?
                guard sqlite3_prepare_v2(db, "INSERT INTO retained_ids VALUES (?)", -1, &retained, nil) == SQLITE_OK
                else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
                defer { sqlite3_finalize(retained) }
                for id in retainedIDs {
                    sqlite3_reset(retained)
                    bindText(retained, 1, id.uuidString)
                    guard sqlite3_step(retained) == SQLITE_DONE else {
                        throw HistoryStoreError.unwritable(lastMessage())
                    }
                }
                try execute(
                    "DELETE FROM content WHERE id NOT IN (SELECT id FROM ordering) AND id NOT IN (SELECT id FROM retained_ids)"
                )
            }

            try execute("COMMIT")

            var nextContent = itemFingerprints
            if let known = knownContent {
                for (id, fp) in known where nextContent[id] == nil {
                    if !needsOrphanCleanup || retainedIDs.contains(id) {
                        nextContent[id] = fp
                    }
                }
            }
            knownContent = nextContent
            lastSavedOrder = nextOrder
        } catch {
            try? execute("ROLLBACK")
            knownContent = nil
            lastSavedOrder = nil
            throw error
        }
    }

    // MARK: - Rows

    // Statements are prepared lazily and reused across the batch so an
    // incremental copy into a large history skips unchanged items with zero
    // SQLite work. Bindings are cleared between items because most columns
    // are optional.
    private func insertMissingContent(_ items: [ClipboardItem]) throws -> [UUID: ContentFingerprint] {
        var fingerprints: [UUID: ContentFingerprint] = Dictionary(minimumCapacity: items.count)
        var lookup: OpaquePointer?
        var update: OpaquePointer?
        var statement: OpaquePointer?
        defer {
            sqlite3_finalize(lookup)
            sqlite3_finalize(update)
            sqlite3_finalize(statement)
        }

        func prepareLookup() throws -> OpaquePointer? {
            if lookup == nil {
                guard sqlite3_prepare_v2(db, "SELECT 1 FROM content WHERE id = ?", -1, &lookup, nil) == SQLITE_OK else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
            }
            return lookup
        }

        func prepareUpdate() throws -> OpaquePointer? {
            if update == nil {
                let updateSQL = """
                    UPDATE content SET kind = ?, text = ?, link = ?, files = ?, source_app = ?, source_bundle = ?, has_rtf = ?
                    WHERE id = ? AND (kind IS NOT ? OR text IS NOT ? OR link IS NOT ? OR files IS NOT ?
                        OR source_app IS NOT ? OR source_bundle IS NOT ? OR has_rtf IS NOT ?)
                    """
                guard sqlite3_prepare_v2(db, updateSQL, -1, &update, nil) == SQLITE_OK else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
            }
            return update
        }

        func prepareInsert() throws -> OpaquePointer? {
            if statement == nil {
                let sql = """
                    INSERT INTO content
                    (id, kind, text, link, image, rtf, files, source_app, source_bundle, image_sha256, image_bytes, has_rtf, image_thumb)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET source_app = excluded.source_app, source_bundle = excluded.source_bundle
                    WHERE content.source_app IS NOT excluded.source_app OR content.source_bundle IS NOT excluded.source_bundle
                    """
                guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
            }
            return statement
        }

        func runUpdate(_ item: ClipboardItem, fingerprint: ContentFingerprint) throws {
            let stmt = try prepareUpdate()
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            let fields: [String?] = [
                fingerprint.kind, fingerprint.text, fingerprint.link,
                fingerprint.files, fingerprint.sourceName, fingerprint.sourceBundle,
            ]
            for (index, value) in fields.enumerated() {
                if let value {
                    bindText(stmt, Int32(index + 1), value)
                    bindText(stmt, Int32(index + 9), value)
                }
            }
            sqlite3_bind_int(stmt, 7, item.hasRTF ? 1 : 0)
            sqlite3_bind_int(stmt, 15, item.hasRTF ? 1 : 0)
            bindText(stmt, 8, item.id.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
        }

        for item in items {
            let fingerprint = ContentFingerprint(item)
            fingerprints[item.id] = fingerprint

            if let known = knownContent {
                if let existing = known[item.id] {
                    if existing == fingerprint {
                        continue
                    }
                    try runUpdate(item, fingerprint: fingerprint)
                    continue
                }
                let missingBlob: Bool
                if case .image(let image) = item.payload, image.inlineData == nil {
                    missingBlob = true
                } else if item.hasRTF && item.rtf == nil {
                    missingBlob = true
                } else {
                    missingBlob = false
                }
                if !missingBlob {
                    let insertStmt = try prepareInsert()
                    sqlite3_reset(insertStmt)
                    sqlite3_clear_bindings(insertStmt)
                    bindContent(of: item, to: insertStmt)
                    guard sqlite3_step(insertStmt) == SQLITE_DONE else {
                        throw HistoryStoreError.unwritable(lastMessage())
                    }
                    continue
                }
            }

            let lookupStmt = try prepareLookup()
            sqlite3_reset(lookupStmt)
            sqlite3_clear_bindings(lookupStmt)
            bindText(lookupStmt, 1, item.id.uuidString)
            let found = sqlite3_step(lookupStmt)
            guard found == SQLITE_ROW || found == SQLITE_DONE else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
            if found == SQLITE_ROW {
                try runUpdate(item, fingerprint: fingerprint)
                continue
            }
            if case .image(let image) = item.payload, image.inlineData == nil {
                throw HistoryStoreError.unwritable("missing image data for new item \(item.id)")
            }
            if item.hasRTF && item.rtf == nil {
                throw HistoryStoreError.unwritable("missing RTF data for new item \(item.id)")
            }
            let insertStmt = try prepareInsert()
            sqlite3_reset(insertStmt)
            sqlite3_clear_bindings(insertStmt)
            bindContent(of: item, to: insertStmt)
            guard sqlite3_step(insertStmt) == SQLITE_DONE else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
        }
        return fingerprints
    }

    private func bindContent(of item: ClipboardItem, to statement: OpaquePointer?) {
        bindText(statement, 1, item.id.uuidString)
        switch item.payload {
        case .text(let value):
            bindText(statement, 2, "text")
            bindText(statement, 3, value)
        case .link(let url):
            bindText(statement, 2, "link")
            bindText(statement, 4, url.absoluteString)
        case .image(let image):
            bindText(statement, 2, "image")
            if let data = image.inlineData {
                bindBlob(statement, 5, data)
                let thumb = autoreleasepool { makeThumbnail(data) }
                if let thumb { bindBlob(statement, 13, thumb) }
            }
            bindText(statement, 10, image.digest)
            sqlite3_bind_int64(statement, 11, Int64(image.byteCount))
        case .fileReferences(let paths):
            bindText(statement, 2, "files")
            if let encoded = try? JSONEncoder().encode(paths) {
                bindText(statement, 7, String(decoding: encoded, as: UTF8.self))
            }
        }
        sqlite3_bind_int(statement, 12, item.hasRTF ? 1 : 0)
        if let rtf = item.rtf {
            bindBlob(statement, 6, rtf)
        }
        if let name = item.source?.name {
            bindText(statement, 8, name)
        }
        if let bundleID = item.source?.bundleID {
            bindText(statement, 9, bundleID)
        }
    }

    private struct OrderingPlan {
        let deletions: [UUID]
        let upserts: [OrderingEntry]
        let nextOrder: [OrderingEntry]
    }

    private func copiedAtMs(_ item: ClipboardItem) -> Int64 {
        Int64((item.copiedAt.timeIntervalSince1970 * 1000).rounded())
    }

    private func syncOrdering(_ items: [ClipboardItem]) throws -> [OrderingEntry] {
        if let prev = lastSavedOrder, !prev.isEmpty, !items.isEmpty,
            let minPosition = prev.first?.position, minPosition > Self.minIncrementalPosition
        {
            if let plan = incrementalOrderingPlan(from: prev, to: items, minPosition: minPosition) {
                try applyIncrementalOrdering(plan)
                return plan.nextOrder
            }
        }
        try execute("DELETE FROM ordering")
        return try insertOrdering(items)
    }

    private func incrementalOrderingPlan(
        from prev: [OrderingEntry], to items: [ClipboardItem], minPosition: Int64
    ) -> OrderingPlan? {
        if let plan = matchSubsequence(from: prev, to: items, headItem: nil, headPosition: nil) {
            return plan
        }
        if let first = items.first,
            let plan = matchSubsequence(
                from: prev, to: Array(items.dropFirst()), headItem: first, headPosition: minPosition - 1)
        {
            return plan
        }
        return nil
    }

    private func matchSubsequence(
        from prev: [OrderingEntry], to tail: [ClipboardItem], headItem: ClipboardItem?, headPosition: Int64?
    ) -> OrderingPlan? {
        var deletions: [UUID] = []
        var upserts: [OrderingEntry] = []
        var nextOrder: [OrderingEntry] = []
        nextOrder.reserveCapacity(tail.count + (headItem == nil ? 0 : 1))

        if let headItem, let headPosition {
            let entry = OrderingEntry(
                id: headItem.id, position: headPosition,
                copiedAtMs: copiedAtMs(headItem), isPinned: headItem.isPinned)
            upserts.append(entry)
            nextOrder.append(entry)
        }

        let headID = headItem?.id
        var prevIndex = 0
        for item in tail {
            if item.id == headID { return nil }
            while prevIndex < prev.count && prev[prevIndex].id != item.id {
                let skipped = prev[prevIndex]
                if skipped.id != headID {
                    deletions.append(skipped.id)
                    if deletions.count + upserts.count > Self.maxIncrementalOrderingDiff { return nil }
                }
                prevIndex += 1
            }
            guard prevIndex < prev.count else { return nil }
            let existing = prev[prevIndex]
            prevIndex += 1
            let ms = copiedAtMs(item)
            let entry = OrderingEntry(
                id: item.id, position: existing.position, copiedAtMs: ms, isPinned: item.isPinned)
            if existing.copiedAtMs != ms || existing.isPinned != item.isPinned {
                upserts.append(entry)
                if deletions.count + upserts.count > Self.maxIncrementalOrderingDiff { return nil }
            }
            nextOrder.append(entry)
        }
        while prevIndex < prev.count {
            let skipped = prev[prevIndex]
            if skipped.id != headID {
                deletions.append(skipped.id)
                if deletions.count + upserts.count > Self.maxIncrementalOrderingDiff { return nil }
            }
            prevIndex += 1
        }
        return OrderingPlan(deletions: deletions, upserts: upserts, nextOrder: nextOrder)
    }

    private func applyIncrementalOrdering(_ plan: OrderingPlan) throws {
        if !plan.deletions.isEmpty {
            var deleteStmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, "DELETE FROM ordering WHERE id = ?", -1, &deleteStmt, nil) == SQLITE_OK else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
            defer { sqlite3_finalize(deleteStmt) }
            for id in plan.deletions {
                sqlite3_reset(deleteStmt)
                sqlite3_clear_bindings(deleteStmt)
                bindText(deleteStmt, 1, id.uuidString)
                guard sqlite3_step(deleteStmt) == SQLITE_DONE else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
            }
        }
        if !plan.upserts.isEmpty {
            let upsertSQL = """
                INSERT INTO ordering (id, position, copied_at_ms, is_pinned) VALUES (?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    position = excluded.position,
                    copied_at_ms = excluded.copied_at_ms,
                    is_pinned = excluded.is_pinned
                """
            var upsertStmt: OpaquePointer?
            guard sqlite3_prepare_v2(db, upsertSQL, -1, &upsertStmt, nil) == SQLITE_OK else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
            defer { sqlite3_finalize(upsertStmt) }
            for entry in plan.upserts {
                sqlite3_reset(upsertStmt)
                sqlite3_clear_bindings(upsertStmt)
                bindText(upsertStmt, 1, entry.id.uuidString)
                sqlite3_bind_int64(upsertStmt, 2, entry.position)
                sqlite3_bind_int64(upsertStmt, 3, entry.copiedAtMs)
                sqlite3_bind_int64(upsertStmt, 4, entry.isPinned ? 1 : 0)
                guard sqlite3_step(upsertStmt) == SQLITE_DONE else {
                    throw HistoryStoreError.unwritable(lastMessage())
                }
            }
        }
    }

    private func insertOrdering(_ items: [ClipboardItem]) throws -> [OrderingEntry] {
        let sql = "INSERT INTO ordering (id, position, copied_at_ms, is_pinned) VALUES (?, ?, ?, ?)"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw HistoryStoreError.unwritable(lastMessage())
        }
        defer { sqlite3_finalize(statement) }
        var entries: [OrderingEntry] = []
        entries.reserveCapacity(items.count)
        for (position, item) in items.enumerated() {
            let ms = copiedAtMs(item)
            sqlite3_reset(statement)
            sqlite3_clear_bindings(statement)
            bindText(statement, 1, item.id.uuidString)
            sqlite3_bind_int64(statement, 2, Int64(position))
            sqlite3_bind_int64(statement, 3, ms)
            sqlite3_bind_int64(statement, 4, item.isPinned ? 1 : 0)
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw HistoryStoreError.unwritable(lastMessage())
            }
            entries.append(
                OrderingEntry(id: item.id, position: Int64(position), copiedAtMs: ms, isPinned: item.isPinned))
        }
        return entries
    }

    private func item(from statement: OpaquePointer?) -> ClipboardItem? {
        guard let idText = columnText(statement, 0), let id = UUID(uuidString: idText),
            let kind = columnText(statement, 1)
        else { return nil }
        let payload: Payload
        switch kind {
        case "text":
            guard let text = columnText(statement, 2) else { return nil }
            payload = .text(text)
        case "link":
            guard let link = columnText(statement, 3), let url = URL(string: link) else { return nil }
            payload = .link(url)
        case "image":
            guard let digest = columnText(statement, 4) else { return nil }
            payload = .image(ImagePayload(digest: digest, byteCount: Int(sqlite3_column_int64(statement, 5))))
        case "files":
            guard let encoded = columnText(statement, 7),
                let paths = try? JSONDecoder().decode([String].self, from: Data(encoded.utf8))
            else { return nil }
            payload = .fileReferences(paths)
        default:
            return nil
        }
        return ClipboardItem(
            id: id,
            payload: payload,
            source: SourceApp(name: columnText(statement, 8), bundleID: columnText(statement, 9)),
            copiedAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 10)) / 1000),
            isPinned: sqlite3_column_int64(statement, 11) == 1,
            hasRTF: sqlite3_column_int(statement, 6) == 1
        )
    }

    func loadImageData(for id: UUID) throws -> Data? {
        try loadBlob(column: "image", statement: &readImageStatement, id: id)
    }

    func loadThumbnailData(for id: UUID) throws -> Data? {
        try loadBlob(column: "image_thumb", statement: &readThumbnailStatement, id: id)
    }

    func loadRTFData(for id: UUID) throws -> Data? {
        try loadBlob(column: "rtf", statement: &readRTFStatement, id: id)
    }

    func saveThumbnailData(_ data: Data, for id: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        var statement: OpaquePointer?
        guard
            sqlite3_prepare_v2(
                db, "UPDATE content SET image_thumb = ? WHERE id = ? AND image_thumb IS NULL", -1, &statement, nil)
                == SQLITE_OK
        else {
            throw HistoryStoreError.unwritable(lastMessage())
        }
        defer { sqlite3_finalize(statement) }
        bindBlob(statement, 1, data)
        bindText(statement, 2, id.uuidString)
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw HistoryStoreError.unwritable(lastMessage())
        }
    }

    func imageIDsMissingThumbnails() throws -> [UUID] {
        readLock.lock()
        defer { readLock.unlock() }
        var statement: OpaquePointer?
        guard
            sqlite3_prepare_v2(
                readDB, "SELECT id FROM content WHERE kind = 'image' AND image_thumb IS NULL", -1, &statement, nil)
                == SQLITE_OK
        else {
            throw HistoryStoreError.unreadable(lastMessage(on: readDB))
        }
        defer { sqlite3_finalize(statement) }
        var ids: [UUID] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            if let text = columnText(statement, 0), let id = UUID(uuidString: text) {
                ids.append(id)
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else {
            throw HistoryStoreError.unreadable(lastMessage(on: readDB))
        }
        return ids
    }

    private func loadBlob(column: String, statement: inout OpaquePointer?, id: UUID) throws -> Data? {
        readLock.lock()
        defer { readLock.unlock() }
        if statement == nil {
            guard
                sqlite3_prepare_v2(readDB, "SELECT \(column) FROM content WHERE id = ?", -1, &statement, nil)
                    == SQLITE_OK
            else {
                throw HistoryStoreError.unreadable(lastMessage(on: readDB))
            }
        }
        let active = statement
        defer {
            // Resetting immediately releases the WAL read snapshot so the
            // writer can checkpoint while keeping the statement compiled.
            sqlite3_reset(active)
            sqlite3_clear_bindings(active)
        }
        bindText(active, 1, id.uuidString)
        let status = sqlite3_step(active)
        guard status == SQLITE_ROW || status == SQLITE_DONE else {
            throw HistoryStoreError.unreadable(lastMessage(on: readDB))
        }
        return status == SQLITE_ROW ? columnBlob(active, 0) : nil
    }

    /// Downsamples image bytes using AppKit only (respecting the Gateway ring
    /// dependency rule). Opaque images encode as JPEG for minimal footprint;
    /// images with visible transparency stay PNG.
    static func generateThumbnail(from data: Data, maxDimension: Int = thumbnailMaxDimension) -> Data? {
        autoreleasepool {
            guard let sourceRep = bitmapRep(from: data),
                sourceRep.pixelsWide > 0, sourceRep.pixelsHigh > 0
            else { return nil }
            let scale = min(1.0, CGFloat(maxDimension) / CGFloat(max(sourceRep.pixelsWide, sourceRep.pixelsHigh)))
            let targetWidth = max(1, Int((CGFloat(sourceRep.pixelsWide) * scale).rounded()))
            let targetHeight = max(1, Int((CGFloat(sourceRep.pixelsHigh) * scale).rounded()))
            guard
                let target = NSBitmapImageRep(
                    bitmapDataPlanes: nil,
                    pixelsWide: targetWidth,
                    pixelsHigh: targetHeight,
                    bitsPerSample: 8,
                    samplesPerPixel: 4,
                    hasAlpha: true,
                    isPlanar: false,
                    colorSpaceName: .deviceRGB,
                    bitmapFormat: [],
                    bytesPerRow: 0,
                    bitsPerPixel: 0
                ),
                let context = NSGraphicsContext(bitmapImageRep: target)
            else { return nil }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            context.imageInterpolation = .high
            sourceRep.draw(in: NSRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
            context.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
            if hasVisibleTransparency(in: target) {
                return target.representation(using: .png, properties: [:])
            }
            return target.representation(
                using: .jpeg, properties: [.compressionFactor: thumbnailJPEGQuality])
        }
    }

    private static func bitmapRep(from data: Data) -> NSBitmapImageRep? {
        if let rep = NSBitmapImageRep(data: data) {
            return rep
        }
        guard let image = NSImage(data: data), let tiff = image.tiffRepresentation else { return nil }
        return NSBitmapImageRep(data: tiff)
    }

    private static func hasVisibleTransparency(in rep: NSBitmapImageRep) -> Bool {
        guard rep.hasAlpha, !rep.isPlanar, rep.samplesPerPixel == 4, rep.bitsPerPixel == 32,
            let bitmap = rep.bitmapData
        else { return false }
        let width = rep.pixelsWide
        let height = rep.pixelsHigh
        let bytesPerRow = rep.bytesPerRow
        let alphaIndex = rep.bitmapFormat.contains(.alphaFirst) ? 0 : 3
        for y in 0..<height {
            let row = bitmap.advanced(by: y * bytesPerRow)
            for x in 0..<width where row[x * 4 + alphaIndex] < 255 {
                return true
            }
        }
        return false
    }

    private func migrateMetadata() throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(content)", -1, &statement, nil) == SQLITE_OK else {
            throw HistoryStoreError.unreadable(lastMessage())
        }
        var columns = Set<String>()
        while sqlite3_step(statement) == SQLITE_ROW { if let name = columnText(statement, 1) { columns.insert(name) } }
        sqlite3_finalize(statement)
        for (name, type) in [
            ("image_sha256", "TEXT"), ("image_bytes", "INTEGER"), ("has_rtf", "INTEGER"), ("image_thumb", "BLOB"),
        ]
        where !columns.contains(name) {
            try execute("ALTER TABLE content ADD COLUMN \(name) \(type)")
        }
        try execute("UPDATE content SET has_rtf = CASE WHEN rtf IS NULL THEN 0 ELSE 1 END WHERE has_rtf IS NULL")
        var ids: [String] = []
        guard
            sqlite3_prepare_v2(
                db, "SELECT id FROM content WHERE kind = 'image' AND (image_sha256 IS NULL OR image_bytes IS NULL)", -1,
                &statement, nil) == SQLITE_OK
        else {
            throw HistoryStoreError.unreadable(lastMessage())
        }
        while sqlite3_step(statement) == SQLITE_ROW { if let id = columnText(statement, 0) { ids.append(id) } }
        sqlite3_finalize(statement)
        for id in ids {
            var read: OpaquePointer?
            guard sqlite3_prepare_v2(db, "SELECT image FROM content WHERE id = ?", -1, &read, nil) == SQLITE_OK else {
                throw HistoryStoreError.unreadable(lastMessage())
            }
            bindText(read, 1, id)
            let status = sqlite3_step(read)
            let data = status == SQLITE_ROW ? columnBlob(read, 0) : nil
            sqlite3_finalize(read)
            guard let data else { throw HistoryStoreError.unreadable("missing image blob") }
            var update: OpaquePointer?
            guard
                sqlite3_prepare_v2(
                    db, "UPDATE content SET image_sha256 = ?, image_bytes = ? WHERE id = ?", -1, &update, nil)
                    == SQLITE_OK
            else { throw HistoryStoreError.unwritable(lastMessage()) }
            bindText(update, 1, ContentDigest.sha256(data))
            sqlite3_bind_int64(update, 2, Int64(data.count))
            bindText(update, 3, id)
            let result = sqlite3_step(update)
            sqlite3_finalize(update)
            guard result == SQLITE_DONE else { throw HistoryStoreError.unwritable(lastMessage()) }
        }
    }

    // MARK: - SQLite helpers

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw HistoryStoreError.unwritable(lastMessage())
        }
    }

    private func bindText(_ statement: OpaquePointer?, _ index: Int32, _ value: String) {
        sqlite3_bind_text(statement, index, value, -1, sqliteTransient)
    }

    private func bindBlob(_ statement: OpaquePointer?, _ index: Int32, _ data: Data) {
        if data.isEmpty {
            sqlite3_bind_zeroblob(statement, index, 0)
            return
        }
        data.withUnsafeBytes { buffer in
            _ = sqlite3_bind_blob(statement, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
        }
    }

    private func columnText(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }

    private func columnBlob(_ statement: OpaquePointer?, _ index: Int32) -> Data? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        let count = Int(sqlite3_column_bytes(statement, index))
        guard count > 0 else { return Data() }
        guard let pointer = sqlite3_column_blob(statement, index) else { return nil }
        return Data(bytes: pointer, count: count)
    }

    private func lastMessage() -> String {
        lastMessage(on: db)
    }

    private func lastMessage(on connection: OpaquePointer?) -> String {
        connection.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown sqlite error"
    }
}
