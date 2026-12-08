import Foundation

/// Tracks backtick fences, including longer fences that contain triple
/// backticks as code. Frontmatter has its own syntax.
struct MarkdownFence {
    enum Line {
        case prose
        case frontmatter
        case opening(language: String)
        case code
        case closing
    }

    private var length = 0
    private var inFrontmatter = false

    mutating func consume(_ line: String, at index: Int) -> Line {
        if index == 0, line.trimmingCharacters(in: .whitespaces) == "---" {
            inFrontmatter = true
            return .frontmatter
        }
        if inFrontmatter {
            if line.trimmingCharacters(in: .whitespaces) == "---" { inFrontmatter = false }
            return .frontmatter
        }

        let text = line.drop(while: { $0 == " " || $0 == "\t" })
        let backticks = text.prefix(while: { $0 == "`" }).count
        guard backticks >= 3 else { return length == 0 ? .prose : .code }
        let info = text.dropFirst(backticks)
        if length > 0 {
            guard backticks >= length, info.allSatisfy({ $0.isWhitespace }) else { return .code }
            length = 0
            return .closing
        }
        guard !info.contains("`") else { return .prose }
        length = backticks
        return .opening(language: info.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? "")
    }
}
