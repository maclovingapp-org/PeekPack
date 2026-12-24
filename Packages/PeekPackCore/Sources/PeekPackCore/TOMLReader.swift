import Foundation

/// A TOML 1.0 reader that keeps the order of keys and tables as written.
public enum TOMLReader {
    public static func parse(_ text: String) throws -> DataNode {
        var parser = Parser(chars: Array(text.unicodeScalars))
        try parser.document()
        return parser.root.freeze(key: nil)
    }

    /// A mutable table or array while parsing.
    final class Builder {
        enum Kind { case table, array, scalar(DataNode.Kind, String) }
        var kind: Kind
        var keys: [String] = []
        var values: [String: Builder] = [:]
        var items: [Builder] = []
        /// Defined by a [header] or by key = value (can't be redefined), versus created implicitly.
        var isExplicit = false
        var isArrayOfTables = false
        var isInline = false

        init(_ kind: Kind) { self.kind = kind }

        func freeze(key: String?) -> DataNode {
            switch kind {
            case .table:
                return DataNode(key: key, kind: .object, children: keys.map { values[$0]!.freeze(key: $0) })
            case .array:
                return DataNode(key: key, kind: .array, children: items.enumerated().map { $1.freeze(key: "\($0)") })
            case let .scalar(kind, value):
                return DataNode(key: key, kind: kind, value: value)
            }
        }

        func child(_ name: String) -> Builder? { values[name] }

        func set(_ name: String, _ builder: Builder) {
            if values[name] == nil { keys.append(name) }
            values[name] = builder
        }
    }

    struct Parser {
        let chars: [Unicode.Scalar]
        var i = 0
        var line = 1
        let root = Builder(.table)
        var current: Builder
        var nodes = 0
        var depth = 0

        init(chars: [Unicode.Scalar]) {
            self.chars = chars
            current = root
            root.isExplicit = true
        }

        func failure(_ message: String) -> ParseFailure { ParseFailure(message: message, line: line) }

        var peek: Unicode.Scalar? { i < chars.count ? chars[i] : nil }

        mutating func advance() { if i < chars.count { if chars[i] == "\n" { line += 1 }; i += 1 } }

        mutating func skipWhitespace() { while let c = peek, c == " " || c == "\t" { i += 1 } }

        mutating func skipWhitespaceCommentsAndNewlines() {
            while let c = peek {
                if c == " " || c == "\t" || c == "\r" || c == "\n" { advance(); continue }
                if c == "#" { while let d = peek, d != "\n" { i += 1 }; continue }
                break
            }
        }

        mutating func endOfLine() throws {
            skipWhitespace()
            if peek == "#" { while let d = peek, d != "\n" { i += 1 } }
            if peek == "\r" { i += 1 }
            guard peek == nil || peek == "\n" else { throw failure("Expected the end of the line") }
            advance()
        }

        mutating func document() throws {
            while true {
                skipWhitespaceCommentsAndNewlines()
                guard let c = peek else { return }
                if c == "[" {
                    try header()
                } else {
                    try keyValue(into: current)
                    try endOfLine()
                }
            }
        }

        mutating func header() throws {
            i += 1
            let arrayOfTables = peek == "["
            if arrayOfTables { i += 1 }
            skipWhitespace()
            let path = try keyPath()
            skipWhitespace()
            guard peek == "]" else { throw failure("Expected “]” to close the table header") }
            i += 1
            if arrayOfTables {
                guard peek == "]" else { throw failure("Expected “]]” to close the array of tables") }
                i += 1
            }
            try endOfLine()

            var table = root
            for (k, name) in path.enumerated() {
                let isLast = k == path.count - 1
                if let existing = table.child(name) {
                    switch existing.kind {
                    case .table:
                        if isLast {
                            if arrayOfTables { throw failure("“\(name)” is already a table") }
                            if existing.isExplicit || existing.isInline { throw failure("The table “\(path.joined(separator: "."))” is defined twice") }
                            existing.isExplicit = true
                        }
                        table = existing
                    case .array:
                        guard existing.isArrayOfTables, let last = existing.items.last else { throw failure("“\(name)” is an array, not a table") }
                        if isLast {
                            guard arrayOfTables else { throw failure("“\(name)” is an array of tables") }
                            let next = Builder(.table)
                            next.isExplicit = true
                            existing.items.append(next)
                            table = next
                        } else {
                            table = last
                        }
                    case .scalar:
                        throw failure("“\(name)” is already a value")
                    }
                } else {
                    if isLast && arrayOfTables {
                        let array = Builder(.array)
                        array.isArrayOfTables = true
                        let next = Builder(.table)
                        next.isExplicit = true
                        array.items.append(next)
                        table.set(name, array)
                        table = next
                    } else {
                        let next = Builder(.table)
                        next.isExplicit = isLast
                        table.set(name, next)
                        table = next
                    }
                }
            }
            current = table
        }

        mutating func keyPath() throws -> [String] {
            var parts: [String] = []
            while true {
                skipWhitespace()
                guard let c = peek else { throw failure("Expected a key") }
                if c == "\"" { parts.append(try basicString()) }
                else if c == "'" { parts.append(try literalString()) }
                else {
                    var s = ""
                    while let d = peek, d.properties.isAlphabetic || ("0"..."9").contains(d) || d == "_" || d == "-" { s.unicodeScalars.append(d); i += 1 }
                    guard !s.isEmpty else { throw failure("Expected a key") }
                    parts.append(s)
                }
                skipWhitespace()
                guard parts.count < ReadingLimits.maxDepth else { throw failure("A key has more than \(ReadingLimits.maxDepth) parts") }
                try countNode()
                if peek == "." { i += 1; continue }
                return parts
            }
        }

        mutating func keyValue(into table: Builder) throws {
            let path = try keyPath()
            skipWhitespace()
            guard peek == "=" else { throw failure("Expected “=” after the key “\(path.joined(separator: "."))”") }
            i += 1
            skipWhitespace()
            // Each part of a dotted key is a level of its own.
            depth += path.count - 1
            defer { depth -= path.count - 1 }
            let value = try self.value()
            var target = table
            for name in path.dropLast() {
                if let existing = target.child(name) {
                    guard case .table = existing.kind, !existing.isInline else { throw failure("“\(name)” is already a value") }
                    target = existing
                } else {
                    let next = Builder(.table)
                    target.set(name, next)
                    target = next
                }
            }
            let last = path.last!
            if target.child(last) != nil { throw failure("The key “\(path.joined(separator: "."))” is defined twice") }
            value.isExplicit = true
            target.set(last, value)
        }

        /// Counts a value towards the limit.
        mutating func countNode() throws {
            nodes += 1
            if nodes > ReadingLimits.maxNodes { throw ReadingLimits.tooManyValues }
        }

        mutating func value() throws -> Builder {
            guard let c = peek else { throw failure("Expected a value") }
            try countNode()
            // Arrays and inline tables call back here for what is inside them.
            guard depth < ReadingLimits.maxDepth else { throw failure("Nested more than \(ReadingLimits.maxDepth) levels deep") }
            depth += 1
            defer { depth -= 1 }
            switch c {
            case "\"":
                if lookahead("\"\"\"") { return Builder(.scalar(.string, try multilineBasicString())) }
                return Builder(.scalar(.string, try basicString()))
            case "'":
                if lookahead("'''") { return Builder(.scalar(.string, try multilineLiteralString())) }
                return Builder(.scalar(.string, try literalString()))
            case "[": return try array()
            case "{": return try inlineTable()
            case "t": try expectWord("true"); return Builder(.scalar(.bool, "true"))
            case "f": try expectWord("false"); return Builder(.scalar(.bool, "false"))
            default:
                var s = ""
                while let d = peek, !(d == "," || d == "]" || d == "}" || d == "\n" || d == "\r" || d == "#") {
                    s.unicodeScalars.append(d)
                    i += 1
                }
                s = s.trimmingCharacters(in: .whitespaces)
                guard !s.isEmpty else { throw failure("Expected a value") }
                return Builder(.scalar(try classify(s), s))
            }
        }

        func classify(_ s: String) throws -> DataNode.Kind {
            let plain = s.replacingOccurrences(of: "_", with: "")
            if ["inf", "+inf", "-inf", "nan", "+nan", "-nan"].contains(plain) { return .number }
            if plain.hasPrefix("0x") || plain.hasPrefix("0o") || plain.hasPrefix("0b") {
                let radix = plain.hasPrefix("0x") ? 16 : plain.hasPrefix("0o") ? 8 : 2
                if Int(plain.dropFirst(2), radix: radix) != nil { return .number }
            }
            if Double(plain) != nil { return .number }
            // Dates and times: 1979-05-27, 07:32:00, 1979-05-27T07:32:00Z.
            let first = s.unicodeScalars.first!
            if ("0"..."9").contains(first), s.contains("-") || s.contains(":") { return .date }
            throw failure("“\(s)” isn't a valid value (strings need quotes)")
        }

        func lookahead(_ s: String) -> Bool {
            var k = i
            for scalar in s.unicodeScalars {
                guard k < chars.count, chars[k] == scalar else { return false }
                k += 1
            }
            return true
        }

        mutating func expectWord(_ word: String) throws {
            guard lookahead(word) else { throw failure("Expected “\(word)”") }
            i += word.unicodeScalars.count
        }

        mutating func array() throws -> Builder {
            i += 1
            let array = Builder(.array)
            while true {
                skipWhitespaceCommentsAndNewlines()
                guard let c = peek else { throw failure("The array isn't closed with “]”") }
                if c == "]" { i += 1; return array }
                array.items.append(try value())
                skipWhitespaceCommentsAndNewlines()
                if peek == "," { i += 1; continue }
                if peek == "]" { i += 1; return array }
                throw failure("Expected “,” or “]” in the array")
            }
        }

        mutating func inlineTable() throws -> Builder {
            i += 1
            let table = Builder(.table)
            table.isInline = true
            skipWhitespace()
            if peek == "}" { i += 1; return table }
            while true {
                skipWhitespace()
                try keyValue(into: table)
                skipWhitespace()
                if peek == "," { i += 1; continue }
                if peek == "}" { i += 1; return table }
                throw failure("Expected “,” or “}” in the inline table")
            }
        }

        mutating func basicString() throws -> String {
            i += 1
            var s = ""
            while let c = peek {
                if c == "\"" { i += 1; return s }
                if c == "\n" { break }
                if c == "\\" { s += try escape(); continue }
                s.unicodeScalars.append(c)
                i += 1
            }
            throw failure("A string isn't closed with a double quote")
        }

        mutating func literalString() throws -> String {
            i += 1
            var s = ""
            while let c = peek {
                if c == "'" { i += 1; return s }
                if c == "\n" { break }
                s.unicodeScalars.append(c)
                i += 1
            }
            throw failure("A string isn't closed with a single quote")
        }

        mutating func multilineBasicString() throws -> String {
            i += 3
            if peek == "\n" { advance() } else if lookahead("\r\n") { i += 1; advance() }
            var s = ""
            while peek != nil {
                if lookahead("\"\"\"") {
                    i += 3
                    // Up to two extra quotes belong to the string.
                    for _ in 0..<2 where peek == "\"" { s += "\""; i += 1 }
                    return s
                }
                if peek == "\\" {
                    i += 1
                    if let n = peek, n == "\n" || n == " " || n == "\t" || n == "\r" {
                        while let w = peek, w == "\n" || w == " " || w == "\t" || w == "\r" { advance() }
                        continue
                    }
                    i -= 1
                    s += try escape()
                    continue
                }
                s.unicodeScalars.append(peek!)
                advance()
            }
            throw failure("A multi-line string isn't closed with \"\"\"")
        }

        mutating func multilineLiteralString() throws -> String {
            i += 3
            if peek == "\n" { advance() }
            var s = ""
            while peek != nil {
                if lookahead("'''") {
                    i += 3
                    for _ in 0..<2 where peek == "'" { s += "'"; i += 1 }
                    return s
                }
                s.unicodeScalars.append(peek!)
                advance()
            }
            throw failure("A multi-line string isn't closed with '''")
        }

        mutating func escape() throws -> String {
            i += 1
            guard let c = peek else { throw failure("Unfinished escape") }
            i += 1
            switch c {
            case "n": return "\n"
            case "t": return "\t"
            case "r": return "\r"
            case "b": return "\u{8}"
            case "f": return "\u{C}"
            case "e": return "\u{1B}"
            case "\"": return "\""
            case "\\": return "\\"
            case "u", "U":
                let width = c == "u" ? 4 : 8
                guard i + width <= chars.count else { throw failure("Bad unicode escape") }
                let hex = String(String.UnicodeScalarView(chars[i..<i + width]))
                i += width
                guard let v = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(v) else { throw failure("Bad unicode escape") }
                return String(Character(scalar))
            default: throw failure("Unknown escape “\\\(c)”")
            }
        }
    }
}
