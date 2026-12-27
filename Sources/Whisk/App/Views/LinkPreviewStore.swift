import AppKit
import LinkPresentation
import SwiftUI

struct LinkPreview {
    let title: String?
    let host: String?
    let icon: NSImage?
    let image: NSImage?

    var hasContent: Bool { title != nil || icon != nil || image != nil }
}

@MainActor
final class LinkPreviewStore: ObservableObject {
    static let shared = LinkPreviewStore()
    static let limit = 512
    static let imageCacheCostLimit = 16 * 1024 * 1024
    // Only text is retained here. Image data lives in the cost-limited cache.
    @Published private(set) var previews: [String: LinkPreview] = [:]
    @Published private(set) var isEnabled = true
    private let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = imageCacheCostLimit
        return cache
    }()
    private var hadIcon: Set<String> = []
    private var hadImage: Set<String> = []
    private var inFlight: Set<String> = []
    private var generation = 0

    func setEnabled(_ enabled: Bool) { isEnabled = enabled }

    func preview(for address: String) -> LinkPreview? {
        guard isEnabled, let metadata = previews[address] else { return nil }
        return LinkPreview(
            title: metadata.title, host: metadata.host,
            icon: images.object(forKey: (address + "#icon") as NSString),
            image: images.object(forKey: (address + "#image") as NSString))
    }

    func needsImageRefetch(for address: String) -> Bool {
        if hadIcon.contains(address), images.object(forKey: (address + "#icon") as NSString) == nil {
            return true
        }
        if hadImage.contains(address), images.object(forKey: (address + "#image") as NSString) == nil {
            return true
        }
        return false
    }

    func load(_ address: String) {
        guard isEnabled, previews[address] == nil || needsImageRefetch(for: address), !inFlight.contains(address),
            let url = URL(string: address), url.scheme != nil
        else { return }
        inFlight.insert(address)
        let requestGeneration = generation
        let provider = LPMetadataProvider()
        provider.timeout = 6
        provider.startFetchingMetadata(for: url) { [weak self] metadata, _ in
            Self.assemble(metadata: metadata, host: url.host) { preview in
                DispatchQueue.main.async {
                    guard let self, self.generation == requestGeneration else { return }
                    self.store(preview, for: address)
                }
            }
        }
    }

    func store(_ preview: LinkPreview, for address: String) {
        if previews.count >= Self.limit, previews[address] == nil {
            previews.removeAll()
            images.removeAllObjects()
            hadIcon.removeAll()
            hadImage.removeAll()
        }
        if let icon = preview.icon, let scaled = Self.downsample(icon, maxDimension: 64) {
            images.setObject(scaled, forKey: (address + "#icon") as NSString, cost: Self.cost(scaled))
            hadIcon.insert(address)
        } else {
            hadIcon.remove(address)
        }
        if let image = preview.image, let scaled = Self.downsample(image, maxDimension: 640) {
            images.setObject(scaled, forKey: (address + "#image") as NSString, cost: Self.cost(scaled))
            hadImage.insert(address)
        } else {
            hadImage.remove(address)
        }
        previews[address] = LinkPreview(title: preview.title, host: preview.host, icon: nil, image: nil)
        inFlight.remove(address)
    }

    func clearImageCache() {
        generation += 1
        inFlight.removeAll()
        images.removeAllObjects()
        // Drop metadata whose in-flight request was cancelled; retained text
        // gives a useful lightweight fallback for completed requests.
        objectWillChange.send()
    }

    nonisolated static func cost(_ image: NSImage) -> Int {
        guard let rep = image.representations.first else { return 0 }
        return rep.pixelsWide * rep.pixelsHigh * 4
    }

    nonisolated static func downsample(_ image: NSImage, maxDimension: Int) -> NSImage? {
        var rect = CGRect(origin: .zero, size: image.size)
        guard let source = image.cgImage(forProposedRect: &rect, context: nil, hints: nil),
            source.width > 0, source.height > 0
        else { return nil }
        let scale = min(1, CGFloat(maxDimension) / CGFloat(max(source.width, source.height)))
        let width = max(1, Int((CGFloat(source.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(source.height) * scale).rounded()))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let result = context.makeImage() else { return nil }
        let output = NSImage(size: NSSize(width: width, height: height))
        output.addRepresentation(NSBitmapImageRep(cgImage: result))
        return output
    }

    nonisolated static func assemble(
        metadata: LPLinkMetadata?, host: String?, completion: @escaping (LinkPreview) -> Void
    ) {
        guard let metadata else {
            completion(LinkPreview(title: nil, host: host, icon: nil, image: nil))
            return
        }
        let group = DispatchGroup()
        var icon: NSImage?
        var image: NSImage?
        group.enter()
        loadImage(from: metadata.iconProvider, maxDimension: 64) {
            icon = $0; group.leave()
        }
        group.enter()
        loadImage(from: metadata.imageProvider, maxDimension: 640) {
            image = $0; group.leave()
        }
        group.notify(queue: .main) {
            completion(LinkPreview(title: metadata.title, host: host, icon: icon, image: image))
        }
    }

    nonisolated static func loadImage(
        from provider: NSItemProvider?, maxDimension: Int = 640, completion: @escaping (NSImage?) -> Void
    ) {
        guard let provider, provider.canLoadObject(ofClass: NSImage.self) else { completion(nil); return }
        _ = provider.loadObject(ofClass: NSImage.self) { object, _ in
            completion((object as? NSImage).flatMap { downsample($0, maxDimension: maxDimension) })
        }
    }
}
