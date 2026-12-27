import Foundation

struct ImagePayload: Hashable {
    let digest: String
    let byteCount: Int
    let inlineData: Data?

    init(_ data: Data) {
        digest = ContentDigest.sha256(data)
        byteCount = data.count
        inlineData = data
    }

    init(digest: String, byteCount: Int, inlineData: Data? = nil) {
        self.digest = digest
        self.byteCount = byteCount
        self.inlineData = inlineData
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.byteCount == rhs.byteCount && lhs.digest == rhs.digest
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(byteCount)
        hasher.combine(digest)
    }
}
