import Foundation

struct PythonHighlighter: SyntaxHighlighter {
    private static let keywords: Set<String> = [
        "and", "as", "assert", "async", "await", "break", "case", "class", "continue",
        "def", "del", "elif", "else", "except", "finally", "for", "from", "global",
        "if", "import", "in", "is", "lambda", "match", "nonlocal", "not", "or",
        "pass", "raise", "return", "try", "while", "with", "yield"
    ]
    private static let constants: Set<String> = ["True", "False", "None"]
    private static let stringPrefixes: Set<String> = ["r", "b", "u", "f", "fr", "rf", "br", "rb", "t", "tr", "rt"]
    private static let builtins: Set<String> = [
        "bool", "bytes", "dict", "enumerate", "float", "int", "len", "list", "object",
        "print", "range", "set", "str", "super", "tuple", "zip"
    ]

    func tokens(for line: String, state: inout HLState) -> [Token] {
        let chars = Array(line)
        var index = 0
        var tokens: [Token] = []

        if let quote = state.pythonTripleQuote {
            let closed = scanString(chars, from: &index, quote: quote, triple: true)
            if closed { state.pythonTripleQuote = nil }
            if index > 0 { tokens.append(Token(start: 0, length: index, kind: .string)) }
        }

        while index < chars.count {
            let start = index
            let character = chars[index]
            let kind: TokenKind
            if character == "#" {
                index = chars.count
                kind = .comment
            } else if isDigit(character) || (character == "." && index + 1 < chars.count && isDigit(chars[index + 1])) {
                scanNumber(chars, from: &index)
                kind = .number
            } else {
                var word = ""
                if character.isLetter || character == "_" {
                    index += 1
                    while index < chars.count, chars[index].isLetter || chars[index].isNumber || chars[index] == "_" {
                        index += 1
                    }
                    word = String(chars[start..<index])
                }
                if index < chars.count, chars[index] == "'" || chars[index] == "\"",
                   word.isEmpty || Self.stringPrefixes.contains(word.lowercased()) {
                    let quote = chars[index]
                    let triple = chars[index...].prefix(3).elementsEqual([quote, quote, quote])
                    index += triple ? 3 : 1
                    let closed = scanString(chars, from: &index, quote: quote, triple: triple)
                    if triple && !closed { state.pythonTripleQuote = quote }
                    kind = .string
                } else if !word.isEmpty {
                    if Self.constants.contains(word) { kind = .constant }
                    else if Self.keywords.contains(word) { kind = .keyword }
                    else if Self.builtins.contains(word) || character.isUppercase { kind = .type }
                    else { continue }
                } else {
                    index += 1
                    guard "()[]{}:.,;@+-*/%&|^<>=!~".contains(character) else { continue }
                    kind = .punctuation
                }
            }
            tokens.append(Token(start: start, length: index - start, kind: kind))
        }
        return tokens
    }

    private func scanString(_ chars: [Character], from index: inout Int, quote: Character, triple: Bool) -> Bool {
        while index < chars.count {
            if chars[index] == "\\" {
                index = min(index + 2, chars.count)
            } else if chars[index] == quote,
                      !triple || chars[index...].prefix(3).elementsEqual([quote, quote, quote]) {
                index += triple ? 3 : 1
                return true
            } else {
                index += 1
            }
        }
        return false
    }

    private func isDigit(_ character: Character) -> Bool { ("0"..."9").contains(character) }

    private func scanNumber(_ chars: [Character], from index: inout Int) {
        if chars[index] == "0", index + 1 < chars.count, "xXoObB".contains(chars[index + 1]) {
            index += 2
            while index < chars.count, "0123456789abcdefABCDEF_".contains(chars[index]) { index += 1 }
            return
        }
        while index < chars.count, isDigit(chars[index]) || chars[index] == "_" { index += 1 }
        if index < chars.count, chars[index] == "." {
            index += 1
            while index < chars.count, isDigit(chars[index]) || chars[index] == "_" { index += 1 }
        }
        if index < chars.count, "eE".contains(chars[index]) {
            index += 1
            if index < chars.count, "+-".contains(chars[index]) { index += 1 }
            while index < chars.count, isDigit(chars[index]) || chars[index] == "_" { index += 1 }
        }
        if index < chars.count, "jJ".contains(chars[index]) { index += 1 }
    }
}
