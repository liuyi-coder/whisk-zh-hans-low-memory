import AppKit
import QuickLookThumbnailing
import SwiftUI

@MainActor
final class FileThumbnailStore: ObservableObject {
    static let shared = FileThumbnailStore()
    static let limit = 512
    static let imageCacheCostLimit = 16 * 1024 * 1024
    private let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = imageCacheCostLimit
        cache.countLimit = limit
        return cache
    }()
    // Keys are lightweight; the cache alone owns images.
    private var keys: Set<String> = []
    private var inFlight: Set<String> = []
    private var generation = 0
    var thumbnails: [String: NSImage] {
        Dictionary(
            uniqueKeysWithValues: keys.compactMap { key in cache.object(forKey: key as NSString).map { (key, $0) } })
    }

    func thumbnail(for path: String) -> NSImage? { cache.object(forKey: path as NSString) }

    func load(_ path: String) {
        guard thumbnail(for: path) == nil, !inFlight.contains(path) else { return }
        inFlight.insert(path)
        let requestGeneration = generation
        let request = QLThumbnailGenerator.Request(
            fileAt: URL(fileURLWithPath: path),
            size: CGSize(width: 202, height: 96), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            let image = representation.map { NSImage(cgImage: $0.cgImage, size: .zero) }
            DispatchQueue.main.async {
                guard let self, self.generation == requestGeneration else { return }
                self.inFlight.remove(path)
                if let image { self.store(image, for: path) }
            }
        }
    }

    func store(_ image: NSImage, for path: String) {
        if keys.count >= Self.limit, !keys.contains(path) { keys.removeAll(); cache.removeAllObjects() }
        objectWillChange.send()
        keys.insert(path)
        cache.setObject(image, forKey: path as NSString, cost: LinkPreviewStore.cost(image))
        inFlight.remove(path)
    }

    func clearCache() {
        generation += 1
        inFlight.removeAll()
        keys.removeAll()
        cache.removeAllObjects()
        objectWillChange.send()
    }
}
