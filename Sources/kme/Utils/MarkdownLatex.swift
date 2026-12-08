import Foundation

struct MarkdownLatexBlock: Equatable {
    let lines: ClosedRange<Int>
    let source: String

    static func find(in lines: ArraySlice<String>) -> [Self] {
        var result: [Self] = []
        var scanner = MarkdownLatexScanner()
        for index in lines.indices {
            if case .blockEnd(let start) = scanner.consume(lines[index], at: index) {
                let source = lines[(start + 1)..<index].joined(separator: "\n")
                if !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result.append(Self(lines: start...index, source: source))
                }
            }
        }
        return result
    }
}

struct MarkdownLatexScanner {
    enum Line {
        case prose, excluded, blockEnd(start: Int)
    }

    private var fence = MarkdownFence()
    private var opening: Int?

    mutating func consume(_ line: String, at index: Int) -> Line {
        if let start = opening {
            guard line.trimmingCharacters(in: .whitespaces) == "$$" else { return .excluded }
            opening = nil
            return .blockEnd(start: start)
        }
        guard case .prose = fence.consume(line, at: index) else { return .excluded }
        if line.utf8.contains(36), line.trimmingCharacters(in: .whitespaces) == "$$" {
            opening = index
            return .excluded
        }
        return .prose
    }
}

struct MarkdownLatexInline: Equatable {
    let range: Range<Int>
    let source: String
    let display: Bool

    static func find(in line: String) -> [Self] {
        guard line.contains("$") else { return [] }
        var spans = MarkdownLineParser.parse(line)
        let offset = spans.first.flatMap { span -> Int? in
            switch span.kind {
            case .heading1, .heading2, .heading3:
                spans = MarkdownLineParser.parse(span.content)
                return span.contentStart
            default: return nil
            }
        } ?? 0
        let protected = spans.compactMap { span -> Range<Int>? in
            switch span.kind {
            case .code, .link: return (span.rawStart + offset)..<(span.rawEnd + offset)
            default: return nil
            }
        }

        let chars = Array(line)
        var result: [Self] = []
        var opening: (index: Int, count: Int)?
        var index = 0
        var protectedIndex = 0
        while index < chars.count {
            if protectedIndex < protected.count, protected[protectedIndex].lowerBound == index {
                index = protected[protectedIndex].upperBound
                protectedIndex += 1
                opening = nil
                continue
            }
            if chars[index] == "\\" {
                index += 2
                continue
            }
            guard chars[index] == "$" else { index += 1; continue }

            let start = index
            while index < chars.count, chars[index] == "$" { index += 1 }
            let count = index - start
            guard count <= 2 else { opening = nil; continue }
            let next = index < chars.count ? chars[index] : nil
            if let match = opening, match.count == count {
                opening = nil
                let content = (match.index + count)..<start
                guard !content.isEmpty else { continue }
                if count == 1, chars[start - 1].isWhitespace || next?.isNumber == true {
                    if let next, !next.isWhitespace { opening = (start, count) }
                    continue
                }
                let source = String(chars[content]).trimmingCharacters(in: .whitespaces)
                if !source.isEmpty {
                    result.append(Self(range: match.index..<index, source: source, display: count == 2))
                }
            } else if let next, count == 2 || !next.isWhitespace {
                opening = (start, count)
            }
        }
        return result
    }
}
