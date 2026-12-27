import Foundation

/// The store serializes access to its connections; this lock protects handler replacement.
enum ImageDataAccess {
    private static let lock = NSLock()
    private static var loader: (UUID) -> Data? = { _ in nil }
    private static var thumbnailLoader: (UUID) -> Data? = { _ in nil }
    private static var thumbnailSaver: (UUID, Data) -> Void = { _, _ in }

    static func setLoader(_ newLoader: @escaping (UUID) -> Data?) {
        lock.lock()
        defer { lock.unlock() }
        loader = newLoader
    }

    static func setThumbnailHandlers(
        loader newLoader: @escaping (UUID) -> Data?,
        saver newSaver: @escaping (UUID, Data) -> Void
    ) {
        lock.lock()
        defer { lock.unlock() }
        thumbnailLoader = newLoader
        thumbnailSaver = newSaver
    }

    static func load(_ image: CardImage) -> Data? {
        if let data = image.inlineData { return data }
        lock.lock()
        let current = loader
        lock.unlock()
        return current(image.id)
    }

    static func loadThumbnail(for id: UUID) -> Data? {
        lock.lock()
        let current = thumbnailLoader
        lock.unlock()
        return current(id)
    }

    static func saveThumbnail(_ data: Data, for id: UUID) {
        lock.lock()
        let current = thumbnailSaver
        lock.unlock()
        current(id, data)
    }
}
