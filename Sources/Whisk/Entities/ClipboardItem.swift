import Foundation

/// A single captured pasteboard entry. The category is classified once at
/// creation — the payload is immutable and classification runs regexes.
struct ClipboardItem: Equatable, Hashable, Identifiable {
    let id: UUID
    let payload: Payload
    let source: SourceApp?
    let copiedAt: Date
    let isPinned: Bool
    let category: ContentCategory
    let rtf: Data?
    let hasRTF: Bool

    init(
        id: UUID, payload: Payload, source: SourceApp?, copiedAt: Date, isPinned: Bool, rtf: Data? = nil,
        hasRTF: Bool? = nil
    ) {
        self.init(
            id: id, payload: payload, source: source, copiedAt: copiedAt, isPinned: isPinned,
            category: payload.category, rtf: rtf, hasRTF: hasRTF ?? (rtf != nil))
    }

    private init(
        id: UUID, payload: Payload, source: SourceApp?, copiedAt: Date, isPinned: Bool,
        category: ContentCategory, rtf: Data?, hasRTF: Bool
    ) {
        self.id = id
        self.payload = payload
        self.source = source
        self.copiedAt = copiedAt
        self.isPinned = isPinned
        self.category = category
        self.rtf = rtf
        self.hasRTF = hasRTF
    }

    var hasInlinePersistedBlobs: Bool {
        if rtf != nil { return true }
        if case .image(let image) = payload, image.inlineData != nil { return true }
        return false
    }

    func detachingPersistedBlobs() -> ClipboardItem {
        let detached: Payload
        if case .image(let image) = payload {
            detached = .image(ImagePayload(digest: image.digest, byteCount: image.byteCount))
        } else {
            detached = payload
        }
        return ClipboardItem(
            id: id, payload: detached, source: source, copiedAt: copiedAt,
            isPinned: isPinned, category: category, rtf: nil, hasRTF: hasRTF)
    }

    func copied(at date: Date, from latest: SourceApp? = nil) -> ClipboardItem {
        let origin: SourceApp?
        if let latest, let source, latest.matches(source) {
            origin = SourceApp(name: latest.name ?? source.name, bundleID: latest.bundleID ?? source.bundleID)
        } else {
            origin = latest ?? source
        }
        return ClipboardItem(
            id: id, payload: payload, source: origin, copiedAt: date, isPinned: isPinned,
            category: category, rtf: rtf, hasRTF: hasRTF)
    }

    /// The same card holding something else: identity, source, date and
    /// pin stay; the kind is classified anew and the formatting, which
    /// described the old words, goes.
    func replacing(payload: Payload) -> ClipboardItem {
        ClipboardItem(id: id, payload: payload, source: source, copiedAt: copiedAt, isPinned: isPinned)
    }

    func pinToggled() -> ClipboardItem {
        ClipboardItem(
            id: id, payload: payload, source: source, copiedAt: copiedAt, isPinned: !isPinned,
            category: category, rtf: rtf, hasRTF: hasRTF)
    }
}
