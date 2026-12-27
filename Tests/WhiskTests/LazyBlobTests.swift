import AppKit
import Foundation
import SQLite3
import Testing

@testable import Whisk

@Suite struct LazyBlobTests {
    private func location() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("whisk-lazy-\(UUID().uuidString)/history.sqlite")
    }

    @Test func sha256KnownVectors() {
        #expect(ContentDigest.sha256(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(
            ContentDigest.sha256(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
        #expect(
            ContentDigest.sha256(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8))
                == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
        )
    }

    @Test func loadsOnlyReferencesAndReadsBlobsOnDemand() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let image = anItem(.image(Data([1, 2, 3])))
        let rich = ClipboardItem(
            id: UUID(), payload: .text("text"), source: nil, copiedAt: Date(), isPinned: false, rtf: Data([4, 5]))
        try store.save([image, rich])
        let loaded = try store.load()
        guard case .image(let reference) = loaded[0].payload else { Issue.record("expected image"); return }
        #expect(reference.inlineData == nil)
        #expect(reference.byteCount == 3)
        #expect(loaded[1].hasRTF && loaded[1].rtf == nil)
        #expect(try store.loadImageData(for: image.id) == Data([1, 2, 3]))
        #expect(try store.loadRTFData(for: rich.id) == Data([4, 5]))
    }

    @Test func legacyMigrationAndDeduplication() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        let id = UUID()
        let sql = """
            CREATE TABLE content (id TEXT PRIMARY KEY, kind TEXT NOT NULL, text TEXT, link TEXT, image BLOB, rtf BLOB, files TEXT, source_app TEXT, source_bundle TEXT);
            CREATE TABLE ordering (id TEXT PRIMARY KEY, position INTEGER NOT NULL, copied_at_ms INTEGER NOT NULL, is_pinned INTEGER NOT NULL);
            INSERT INTO content(id, kind, image, rtf) VALUES ('\(id.uuidString)', 'image', X'010203', X'0405');
            INSERT INTO ordering VALUES ('\(id.uuidString)', 0, 1000, 0);
            """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)
        let store = try SQLiteHistoryStore(databaseURL: url)
        let items = try store.load()
        let item = try #require(items.first)
        #expect(item.hasRTF && item.rtf == nil)
        #expect(try store.loadRTFData(for: id) == Data([4, 5]))
        let history = History(items: items).recording(.image(Data([1, 2, 3])), from: nil, at: Date())
        #expect(history.items.count == 1 && history.items[0].id == id)
    }

    @Test func deleteAndClearUndoKeepBlobsUntilEvictedOrRestarted() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let board = ScriptedPasteboard()
        let image = anItem(.image(Data([1, 2, 3])))
        let rich = ClipboardItem(
            id: UUID(), payload: .text("text"), source: nil, copiedAt: Date(), isPinned: false, rtf: Data([4, 5]))
        try store.save([image, rich])
        let controller = ClipboardController(pasteboard: board, store: store, clock: FakeClock()) { _ in }
        controller.delete(image.id)
        #expect(controller.undo())
        #expect(controller.select(image.id))
        #expect(board.written.last == .image(Data([1, 2, 3])))
        controller.clear()
        #expect(controller.undo())
        #expect(controller.select(rich.id))
        #expect(board.writtenRTF.last! == Data([4, 5]))
        controller.delete(image.id)
        for _ in 0..<20 { controller.edit(rich.id, text: UUID().uuidString) }
        #expect(try store.loadImageData(for: image.id) == nil)
        controller.clear()
        #expect(try store.loadRTFData(for: rich.id) == Data([4, 5]))
        _ = try SQLiteHistoryStore(databaseURL: url).load()
        #expect(try store.loadRTFData(for: rich.id) == nil)
    }

    @Test func twentiethUndoRestoresImageAndRichText() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let image = anItem(.image(Data([7, 8])))
        let rich = ClipboardItem(
            id: UUID(), payload: .text("original"), source: nil, copiedAt: Date(), isPinned: false, rtf: Data([9]))
        try store.save([image, rich])
        let board = ScriptedPasteboard()
        let controller = ClipboardController(pasteboard: board, store: store, clock: FakeClock()) { _ in }
        controller.delete(image.id)
        for i in 0..<19 { controller.edit(rich.id, text: "edit \(i)") }
        for _ in 0..<20 { #expect(controller.undo()) }
        #expect(!controller.undo())
        #expect(controller.select(image.id))
        #expect(board.written.last == .image(Data([7, 8])))
        #expect(controller.select(rich.id))
        #expect(board.writtenRTF.last! == Data([9]))
    }

    @Test func missingImageDoesNotWriteAndEditsPersist() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let image = anItem(.image(Data([1])))
        let text = anItem(.text("old"))
        try store.save([image, text])
        let board = ScriptedPasteboard()
        let logger = RecordingLogger()
        let controller = ClipboardController(pasteboard: board, store: store, clock: FakeClock(), logger: logger) { _ in
        }
        controller.edit(text.id, text: "new")
        #expect(try store.load().first(where: { $0.id == text.id })?.payload == .text("new"))
        try store.save([text])
        #expect(!controller.select(image.id))
        #expect(board.written.isEmpty && !logger.messages.isEmpty)
    }

    @Test func captureDetachesAndMissingQueuedImageDoesNotWrite() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let board = ScriptedPasteboard()
        board.pendingSnapshots = [PasteboardSnapshot(payload: .image(Data([2, 3])), source: nil)]
        let result = try CaptureClipboardChange(pasteboard: board, clock: FakeClock(), store: store)(into: History())
        let item = try #require(result.items.first)
        guard case .image(let image) = item.payload else { Issue.record("expected image"); return }
        #expect(image.inlineData == nil)
        #expect(try store.loadImageData(for: item.id) == Data([2, 3]))
        let controller = ClipboardController(pasteboard: board, store: store, clock: FakeClock()) { _ in }
        controller.toggleStack(item.id)
        try store.save([])
        #expect(!controller.popStack())
        #expect(board.written.isEmpty)
    }

    @Test func concurrentReadsAndWrites() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let image = anItem(.image(Data(repeating: 42, count: 1024)))
        try store.save([image])
        DispatchQueue.concurrentPerform(iterations: 100) { index in
            if index.isMultiple(of: 5) {
                try? store.save([image])
            } else {
                #expect((try? store.loadImageData(for: image.id)) == Data(repeating: 42, count: 1024))
            }
        }
    }

    private func makePNGData(width: Int, height: Int, alpha: CGFloat = 1.0) throws -> Data {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: width,
                pixelsHigh: height,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bitmapFormat: [],
                bytesPerRow: 0,
                bitsPerPixel: 0
            ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(calibratedRed: 0.2, green: 0.6, blue: 0.4, alpha: alpha).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: width, height: height)).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    @Test func newImagesGenerateCompactThumbnailsAndPreserveTransparency() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let opaquePNG = try makePNGData(width: 1200, height: 800, alpha: 1.0)
        let transparentPNG = try makePNGData(width: 900, height: 600, alpha: 0.5)
        let opaqueItem = anItem(.image(opaquePNG))
        let transparentItem = anItem(.image(transparentPNG))
        try store.save([opaqueItem, transparentItem])

        let opaqueThumb = try #require(try store.loadThumbnailData(for: opaqueItem.id))
        let opaqueRep = try #require(NSBitmapImageRep(data: opaqueThumb))
        #expect(max(opaqueRep.pixelsWide, opaqueRep.pixelsHigh) == SQLiteHistoryStore.thumbnailMaxDimension)
        #expect(opaqueThumb.starts(with: [0xFF, 0xD8]))

        let transparentThumb = try #require(try store.loadThumbnailData(for: transparentItem.id))
        let transparentRep = try #require(NSBitmapImageRep(data: transparentThumb))
        #expect(max(transparentRep.pixelsWide, transparentRep.pixelsHigh) == SQLiteHistoryStore.thumbnailMaxDimension)
        #expect(transparentThumb.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(try store.imageIDsMissingThumbnails().isEmpty)
    }

    @Test func legacyMigrationAddsNullableThumbColumnAndAllowsLazyBackfill() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let png = try makePNGData(width: 800, height: 400)
        let id = UUID()
        var db: OpaquePointer?
        #expect(sqlite3_open(url.path, &db) == SQLITE_OK)
        let hex = png.map { String(format: "%02x", $0) }.joined()
        let sql = """
            CREATE TABLE content (id TEXT PRIMARY KEY, kind TEXT NOT NULL, text TEXT, link TEXT, image BLOB, rtf BLOB, files TEXT, source_app TEXT, source_bundle TEXT);
            CREATE TABLE ordering (id TEXT PRIMARY KEY, position INTEGER NOT NULL, copied_at_ms INTEGER NOT NULL, is_pinned INTEGER NOT NULL);
            INSERT INTO content(id, kind, image) VALUES ('\(id.uuidString)', 'image', X'\(hex)');
            INSERT INTO ordering VALUES ('\(id.uuidString)', 0, 1000, 0);
            """
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        sqlite3_close(db)

        let store = try SQLiteHistoryStore(databaseURL: url)
        #expect(try store.loadThumbnailData(for: id) == nil)
        #expect(try store.imageIDsMissingThumbnails() == [id])
        #expect(try store.loadImageData(for: id) == png)

        let thumb = try #require(SQLiteHistoryStore.generateThumbnail(from: png))
        try store.saveThumbnailData(thumb, for: id)
        try store.saveThumbnailData(Data([9, 9, 9]), for: id)
        #expect(try store.loadThumbnailData(for: id) == thumb)
        #expect(try store.imageIDsMissingThumbnails().isEmpty)
    }

    @Test func concurrentThumbnailReadsAndWritesUseWALReader() throws {
        let url = location()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = try SQLiteHistoryStore(databaseURL: url)
        let png = try makePNGData(width: 600, height: 400)
        let image = anItem(.image(png))
        try store.save([image])
        let expectedThumb = try #require(try store.loadThumbnailData(for: image.id))
        DispatchQueue.concurrentPerform(iterations: 80) { index in
            if index.isMultiple(of: 8) {
                try? store.save([anItem(.text("tick \(index)")), image])
            } else {
                #expect((try? store.loadThumbnailData(for: image.id)) == expectedThumb)
            }
        }
    }
}
