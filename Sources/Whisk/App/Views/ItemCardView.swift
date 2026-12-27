import ImageIO
import SwiftUI

/// Equatable on the view state alone: the action closures never compare
/// equal, and without this every card would rebuild (and visibly flash) on
/// each selection move.
struct ItemCardView: View, Equatable {
    let card: CardViewState
    /// Every menu entry, shortcut and gesture of the card lands here.
    let actions: PanelActions
    /// One cursor at a time: while vim's search mode holds it, the ring
    /// stays off even though the selection survives underneath.
    var showsSelection = true
    /// The card's side before the selection zoom; Settings offers three.
    var side: CGFloat = 200

    static func == (lhs: ItemCardView, rhs: ItemCardView) -> Bool {
        lhs.card == rhs.card && lhs.showsSelection == rhs.showsSelection && lhs.side == rhs.side
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asyncThumbnail: (id: UUID, image: NSImage)?

    private static let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var zoomedSide: CGFloat {
        side * HistoryViewStateStore.selectionZoom
    }

    private var selectedSide: CGFloat {
        card.isSelected ? zoomedSide : side
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            footer
        }
        // The selection zoom needs both mechanisms at once: scaleEffect
        // grows the SwiftUI-drawn content (text, icons, ring), while the
        // frosted backdrop — an AppKit view that ignores transforms —
        // grows geometrically to the same size. Same factor, same curve:
        // they track. The outer slot stays constant so neighbors never
        // shift.
        .frame(width: side, height: side)
        .overlay(selectionRing)
        .scaleEffect(card.isSelected ? HistoryViewStateStore.selectionZoom : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: card.isSelected)
        .frame(width: zoomedSide, height: zoomedSide)
        .background {
            Color.clear
                .frame(width: selectedSide, height: selectedSide)
                .liquidGlass(
                    in: Self.shape,
                    cornerRadius: 18,
                    tint: SourceAppStyle.resolve(bundleID: card.sourceBundleID)
                        .surfaceTint(dark: scheme == .dark)
                )
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: card.isSelected)
        }
        .contentShape(Rectangle())
        .grabPointer()
        .onDrag {
            actions.dragBegan()
            return Self.dragProvider(for: card.dragPayload)
        }
        .onTapGesture { actions.select(card.id) }
        // Continuous, not enter/exit: after a keyboard scroll parks a card
        // under the pointer, the very first real movement inside it must
        // reclaim the selection — without crossing a card edge first.
        .onContinuousHover { phase in
            if case .active = phase, MouseActivity.movedRecently {
                actions.highlight(card.id)
            }
        }
        .contextMenu { contextMenu }
        // One VoiceOver element per card: the presenter's label and value
        // say it all, the icons and texts inside are decorative.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.accessibilityLabel)
        .accessibilityValue(card.accessibilityValue)
        .accessibilityHint(localized("Pastes this card"))
        .accessibilityAddTraits(card.isSelected && showsSelection ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction(.default) { actions.select(card.id) }
        .accessibilityAction(named: Text(localized("Copy"))) { actions.copy(card.id) }
        .accessibilityAction(named: Text(card.isPinned ? localized("Unpin") : localized("Pin"))) {
            actions.togglePin(card.id)
        }
        .accessibilityAction(named: Text(localized("Delete"))) { actions.delete(card.id) }
    }

    /// Everything the card can do, in the order a hand reads it: put it
    /// somewhere, act on what it holds, keep it, take it away.
    @ViewBuilder private var contextMenu: some View {
        Button(localized("Copy")) { actions.copy(card.id) }
        Button(localized("Paste as Plain Text")) { actions.selectPlain(card.id) }
        if card.transformable {
            Menu(localized("Paste as…")) {
                ForEach(TextTransform.allCases, id: \.rawValue) { transform in
                    Button(transform.label) { actions.transform(card.id, transform) }
                }
            }
        }
        Divider()
        if case .link(let url) = card.dragPayload {
            Button(localized("Open Link")) { actions.openLink(url) }
        }
        if case .files(let paths) = card.dragPayload {
            Button(localized("Reveal in Finder")) { actions.revealFiles(paths) }
        }
        if card.saveable {
            Button(localized("Save As…")) { actions.saveToDisk(card.dragPayload) }
        }
        Divider()
        if card.transformable {
            Button(localized("Edit…")) { actions.beginEditing(card) }
        }
        Button(card.isPinned ? localized("Unpin") : localized("Pin")) { actions.togglePin(card.id) }
        Button(card.stackPosition == nil ? localized("Add to Paste Stack") : localized("Remove from Paste Stack")) {
            actions.stack(card.id)
        }
        Divider()
        if let bundleID = card.sourceBundleID {
            Button(String(format: localized("Exclude %@"), card.sourceLabel)) {
                actions.excludeSource(bundleID, card.sourceLabel)
            }
        }
        if let key = card.sourceKey {
            Button(String(format: localized("Delete All from %@"), card.sourceLabel), role: .destructive) {
                actions.deleteAllFromSource(key)
            }
        }
        Button(localized("Delete"), role: .destructive) { actions.delete(card.id) }
    }

    @ViewBuilder private var selectionRing: some View {
        if card.isSelected && showsSelection {
            Self.shape
                .strokeBorder(Color.matcha, lineWidth: 2)
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            if let icon = SourceAppStyle.resolve(bundleID: card.sourceBundleID).icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 20, height: 20)
            } else {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Text(card.sourceLabel)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
            Spacer()
            if let position = card.stackPosition {
                HStack(spacing: 3) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 8))
                    Text("\(position)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                }
                .foregroundStyle(Color.matcha)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.matcha.opacity(0.18)))
            }
            if card.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 9))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var preview: some View {
        switch card.preview {
        case .text(let value):
            // A plain Text unless there is something to underline: the
            // attributed path costs more and runs only under a live query.
            Group {
                if card.matches.isEmpty {
                    Text(value)
                } else {
                    Text(CodeTextView.highlighted(value, matches: card.matches))
                }
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mask(bottomFade)
        case .color(let code, let rgb):
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(red: rgb.red, green: rgb.green, blue: rgb.blue).opacity(rgb.alpha))
                    .frame(height: 86)
                Text(code)
                    .font(.callout.monospaced())
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
        case .code(let text, let tokens):
            CodeTextView(text: text, tokens: tokens, lineLimit: nil, matches: card.matches)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .mask(bottomFade)
        case .link(let address):
            LinkPreviewView(address: address, size: .card)
                .padding(.horizontal, 14)
        case .image(let reference):
            if let image = displayedImage(for: card.id, reference: reference) {
                // Color.clear takes exactly the offered space; the filling
                // image lives in an overlay so its ideal size can never
                // inflate the layout, and the clip keeps it inside.
                Color.clear
                    .overlay(
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 14)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
                    .overlay(
                        Image(systemName: "photo")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(.secondary.opacity(0.5))
                    )
                    .padding(.horizontal, 14)
                    .task(id: card.id) {
                        Self.loadThumbnailAsync(for: card.id, reference: reference) { image in
                            if let image {
                                asyncThumbnail = (id: card.id, image: image)
                            }
                        }
                    }
            }
        case .files(let names, let overflow, let thumbnailPath):
            FilePreviewView(names: names, overflow: overflow, thumbnailPath: thumbnailPath, size: .card)
                .padding(.horizontal, 14)
        }
    }

    /// Overflowing text melts into the card's bottom edge instead of being
    /// chopped: full opacity everywhere but the last stretch, which fades
    /// to nothing. Short content never reaches the fade zone.
    private var bottomFade: some View {
        VStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 26)
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Text(card.timeLabel)
            Spacer()
            if let detail = card.detailLabel {
                Text(detail)
                Text("·")
            }
            Text(card.kindLabel)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    /// Cards can be dragged straight into other applications; the presenter
    /// decided what travels, this only wraps it for the drag session.
    static func dragProvider(for payload: DragPayload) -> NSItemProvider {
        switch payload {
        case .text(let value):
            return NSItemProvider(object: value as NSString)
        case .link(let url):
            return NSItemProvider(object: url as NSURL)
        case .image(let reference):
            if let data = reference.inlineData {
                return NSImage(data: data).map { NSItemProvider(object: $0) } ?? NSItemProvider()
            }
            let provider = NSItemProvider()
            provider.registerDataRepresentation(forTypeIdentifier: "public.png", visibility: .all) { completion in
                completion(ImageDataAccess.load(reference), nil)
                return nil
            }
            return provider
        case .files(let paths):
            // One provider per drag session: the first file travels.
            if let path = paths.first,
                let provider = NSItemProvider(contentsOf: URL(fileURLWithPath: path))
            {
                return provider
            }
            return NSItemProvider()
        }
    }

    // Decoding image bytes during a body evaluation is visible as a flash,
    // so each card decodes once into a card-sized thumbnail — and the rail
    // prewarms the hot window off the main thread, so a card entering the
    // scroll window arrives already decoded. A cost-bounded dictionary lets
    // closing the panel retain the first-screen hot thumbnails while dropping
    // scrolled-past entries.
    private struct CacheEntry {
        let image: NSImage
        let cost: Int
        var lastAccess: UInt64
    }

    private static let cacheLock = NSLock()
    private static var cacheEntries: [UUID: CacheEntry] = [:]
    private static var cacheTotalCost = 0
    private static var cacheAccessCounter: UInt64 = 0
    private static var prewarmGeneration = 0
    private static var inFlightLoads: [UUID: [(NSImage?) -> Void]] = [:]
    private static let imageCacheCostLimit = 32 * 1024 * 1024
    private static let thumbnailMaxDimension = 480
    private static let prewarmQueue = DispatchQueue(label: "whisk.card-prewarm", qos: .utility)
    private static let loadQueue = DispatchQueue(label: "whisk.card-thumb-load", qos: .userInitiated)

    private func displayedImage(for id: UUID, reference: CardImage) -> NSImage? {
        if let cached = Self.cachedImage(for: id) {
            return cached
        }
        if let asyncThumbnail, asyncThumbnail.id == id {
            return asyncThumbnail.image
        }
        // Only small in-memory images (fixtures / previews) decode inline;
        // SQLite-backed history images never block the main thread.
        if let data = reference.inlineData {
            return Self.decodeAndCacheInline(for: id, data: data)
        }
        return nil
    }

    static func cachedImage(for id: UUID) -> NSImage? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard var entry = cacheEntries[id] else { return nil }
        cacheAccessCounter &+= 1
        entry.lastAccess = cacheAccessCounter
        cacheEntries[id] = entry
        return entry.image
    }

    private static func storeCached(_ image: NSImage, for id: UUID, expectedGeneration: Int? = nil) {
        let cost = imageCost(of: image)
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let expectedGeneration, expectedGeneration != prewarmGeneration {
            return
        }
        if let previous = cacheEntries[id] {
            cacheTotalCost -= previous.cost
        }
        cacheAccessCounter &+= 1
        cacheEntries[id] = CacheEntry(image: image, cost: cost, lastAccess: cacheAccessCounter)
        cacheTotalCost += cost
        while cacheTotalCost > imageCacheCostLimit, !cacheEntries.isEmpty {
            guard let oldest = cacheEntries.min(by: { $0.value.lastAccess < $1.value.lastAccess })?.key else { break }
            if let removed = cacheEntries.removeValue(forKey: oldest) {
                cacheTotalCost -= removed.cost
            }
        }
    }

    /// Decodes the thumbnails of the first viewport window in the background,
    /// preferring pre-generated SQLite thumbnails.
    static func prewarm(_ cards: [CardViewState]) {
        cacheLock.lock()
        let generation = prewarmGeneration
        cacheLock.unlock()
        for card in cards.prefix(24) {
            guard case .image(let reference) = card.preview else { continue }
            guard cachedImage(for: card.id) == nil else { continue }
            prewarmQueue.async {
                guard cachedImage(for: card.id) == nil,
                    let image = loadThumbnailImage(for: card.id, reference: reference)
                else { return }
                storeCached(image, for: card.id, expectedGeneration: generation)
            }
        }
    }

    /// Prewarms a single newly captured image thumbnail while the panel is
    /// hidden, keeping the next open instant without presenting the history.
    static func prewarmThumbnail(id: UUID) {
        guard cachedImage(for: id) == nil else { return }
        cacheLock.lock()
        let generation = prewarmGeneration
        cacheLock.unlock()
        prewarmQueue.async {
            guard cachedImage(for: id) == nil,
                let image = loadThumbnailImage(for: id, reference: CardImage(id: id, inlineData: nil))
            else { return }
            storeCached(image, for: id, expectedGeneration: generation)
        }
    }

    /// Loads a missed thumbnail on a user-initiated queue and notifies on the
    /// main thread once decoded, coalescing duplicate requests for the same card.
    static func loadThumbnailAsync(for id: UUID, reference: CardImage, completion: @escaping (NSImage?) -> Void) {
        if let cached = cachedImage(for: id) {
            completion(cached)
            return
        }
        cacheLock.lock()
        if inFlightLoads[id] != nil {
            inFlightLoads[id]?.append(completion)
            cacheLock.unlock()
            return
        }
        inFlightLoads[id] = [completion]
        cacheLock.unlock()
        loadQueue.async {
            let image = loadThumbnailImage(for: id, reference: reference)
            if let image {
                storeCached(image, for: id)
            }
            cacheLock.lock()
            let callbacks = inFlightLoads.removeValue(forKey: id) ?? []
            cacheLock.unlock()
            DispatchQueue.main.async {
                for callback in callbacks {
                    callback(image)
                }
            }
        }
    }

    private static func decodeAndCacheInline(for id: UUID, data: Data) -> NSImage? {
        guard let image = thumbnail(from: data) else { return nil }
        storeCached(image, for: id)
        return image
    }

    private static func loadThumbnailImage(for id: UUID, reference: CardImage) -> NSImage? {
        autoreleasepool {
            if reference.inlineData == nil, let thumbData = ImageDataAccess.loadThumbnail(for: id),
                let image = thumbnail(from: thumbData)
            {
                return image
            }
            guard let fullData = ImageDataAccess.load(reference),
                let image = thumbnail(from: fullData)
            else { return nil }
            if reference.inlineData == nil, let encoded = encodeThumbnail(image) {
                ImageDataAccess.saveThumbnail(encoded, for: id)
            }
            return image
        }
    }

    static func trimPreviewCache(keeping ids: Set<UUID>) {
        cacheLock.lock()
        prewarmGeneration += 1
        cacheEntries = cacheEntries.filter { ids.contains($0.key) }
        cacheTotalCost = cacheEntries.values.reduce(0) { $0 + $1.cost }
        cacheLock.unlock()
    }

    static func clearPreviewCache() {
        trimPreviewCache(keeping: [])
    }

    static var cachedThumbnailCount: Int {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cacheEntries.count
    }

    private static func imageCost(of image: NSImage) -> Int {
        guard let representation = image.representations.first else { return 0 }
        return representation.pixelsWide * representation.pixelsHigh * 4
    }

    private static func thumbnail(from data: Data) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMaxDimension,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    private static func encodeThumbnail(_ image: NSImage) -> Data? {
        var rect = NSRect(origin: .zero, size: image.size)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        if cgImage.alphaInfo != .none && cgImage.alphaInfo != .noneSkipFirst && cgImage.alphaInfo != .noneSkipLast,
            let bitmap = rep.bitmapData, !rep.isPlanar, rep.samplesPerPixel == 4, rep.bitsPerPixel == 32
        {
            let alphaIndex = rep.bitmapFormat.contains(.alphaFirst) ? 0 : 3
            for y in 0..<rep.pixelsHigh {
                let row = bitmap.advanced(by: y * rep.bytesPerRow)
                for x in 0..<rep.pixelsWide where row[x * 4 + alphaIndex] < 255 {
                    return rep.representation(using: .png, properties: [:])
                }
            }
        }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.80])
    }
}
