import Foundation

/// Splits Swift source into lines twice: as written (`raw`) and with every
/// comment and string literal blanked out (`codeOnly`). Both arrays have
/// the same number of lines, so line numbers agree.
///
/// Limits: code inside a string interpolation `\( ... )` is treated as part
/// of the string, and this is a lexer, not a parser.
public struct CodeLines: Sendable {
    public let raw: [String]
    public let codeOnly: [String]

    public init(_ text: String) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        raw = normalized.components(separatedBy: "\n")
        codeOnly = CodeLines.blankNonCode(normalized).components(separatedBy: "\n")
    }

    private enum State {
        case code
        case lineComment
        case blockComment(depth: Int)
        case string(hashes: Int, multiline: Bool)
    }

    static func blankNonCode(_ text: String) -> String {
        // Work on Unicode scalars, not Characters: a newline followed by a
        // combining mark is one Character, and blanking it as one would lose
        // a line break and make `raw` and `codeOnly` disagree on line count.
        let c = Array(text.unicodeScalars)
        var out: [Unicode.Scalar] = []
        out.reserveCapacity(c.count)
        var state = State.code
        var i = 0

        func at(_ k: Int) -> Unicode.Scalar? { k < c.count ? c[k] : nil }
        func matches(_ s: String, from k: Int) -> Bool {
            let p = Array(s.unicodeScalars)
            guard k + p.count <= c.count else { return false }
            return Array(c[k..<(k + p.count)]) == p
        }
        func blank(_ n: Int) {
            for k in i..<min(i + n, c.count) { out.append(c[k] == "\n" ? "\n" : " ") }
            i += n
        }

        while i < c.count {
            switch state {
            case .code:
                if matches("//", from: i) {
                    state = .lineComment
                    blank(2)
                } else if matches("/*", from: i) {
                    state = .blockComment(depth: 1)
                    blank(2)
                } else if c[i] == "#" || c[i] == "\"" {
                    var hashes = 0
                    while at(i + hashes) == "#" { hashes += 1 }
                    if at(i + hashes) == "\"" {
                        let multiline = matches("\"\"\"", from: i + hashes)
                        state = .string(hashes: hashes, multiline: multiline)
                        blank(hashes + (multiline ? 3 : 1))
                    } else {
                        out.append(c[i])
                        i += 1
                    }
                } else {
                    out.append(c[i])
                    i += 1
                }
            case .lineComment:
                if c[i] == "\n" {
                    state = .code
                    out.append("\n")
                    i += 1
                } else {
                    blank(1)
                }
            case .blockComment(let depth):
                if matches("/*", from: i) {
                    state = .blockComment(depth: depth + 1)
                    blank(2)
                } else if matches("*/", from: i) {
                    state = depth == 1 ? .code : .blockComment(depth: depth - 1)
                    blank(2)
                } else {
                    blank(1)
                }
            case .string(let hashes, let multiline):
                let quote = multiline ? "\"\"\"" : "\""
                let terminator = quote + String(repeating: "#", count: hashes)
                let terminatorLength = terminator.unicodeScalars.count
                if hashes == 0 && c[i] == "\\" && at(i + 1) != nil && at(i + 1) != "\n" {
                    blank(2)
                } else if matches(terminator, from: i) {
                    state = .code
                    blank(terminatorLength)
                } else if c[i] == "\n" && !multiline {
                    // An unterminated single-line string ends at the line break.
                    state = .code
                    out.append("\n")
                    i += 1
                } else {
                    blank(1)
                }
            }
        }
        var result = String.UnicodeScalarView()
        result.append(contentsOf: out)
        return String(result)
    }
}
