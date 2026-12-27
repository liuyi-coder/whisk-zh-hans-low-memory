import Foundation

/// A colored span inside a code preview, in UTF-16 offsets so views can
/// apply attributes without re-parsing.
struct CodeToken: Equatable {
    enum Kind: Equatable {
        case keyword
        case string
        case comment
        case number
    }

    let kind: Kind
    let start: Int
    let length: Int
}

/// Language-agnostic tokenization for code previews. Whether text *is*
/// code is the kernel's call (`Payload.category`); coloring it is ours.
enum CodeHighlighter {
    static func tokens(in text: String, limit: Int = 4000) -> [CodeToken] {
        // Previews show a handful of lines; tokenizing megabytes of a
        // copied file would be wasted work.
        let scanned = String(text.prefix(limit))
        let range = NSRange(scanned.startIndex..., in: scanned)
        var claimed = [Bool](repeating: false, count: range.length)
        var result: [CodeToken] = []
        for (kind, pattern) in passes {
            guard let pattern else { continue }
            pattern.enumerateMatches(in: scanned, range: range) { match, _, _ in
                guard let found = match?.range, found.length > 0 else { return }
                let indices = found.location..<(found.location + found.length)
                guard !indices.contains(where: { claimed[$0] }) else { return }
                for index in indices { claimed[index] = true }
                result.append(CodeToken(kind: kind, start: found.location, length: found.length))
            }
        }
        return result.sorted { $0.start < $1.start }
    }

    // Comments and strings run first so keywords inside them stay claimed.
    // Optional patterns degrade to no color instead of trapping; a test
    // compiles every one of them once.
    static let passes: [(CodeToken.Kind, NSRegularExpression?)] = [
        (.comment, regex("//[^\\n]*|/\\*[\\s\\S]*?\\*/|(?<=^|\\s)#(?!include)[^\\n]*")),
        (.string, regex("\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'")),
        (
            .keyword,
            regex(
                "\\b(?:func|def|fn|let|var|const|import|from|return|if|else|elif|for|while|switch"
                    + "|case|class|struct|enum|protocol|extension|public|private|internal|final|static"
                    + "|guard|defer|async|await|try|catch|throw|throws|impl|pub|mut|match|do|end"
                    + "|defmodule|defp|nil|null|true|false|self|this|new|void|int|string|bool)\\b"
            )
        ),
        (.number, regex("\\b\\d+(?:\\.\\d+)?\\b")),
    ]

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern)
    }
}
