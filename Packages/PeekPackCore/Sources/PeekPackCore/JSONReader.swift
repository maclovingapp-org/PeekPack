import Foundation

/// A JSON parser that keeps key order, accepts comments, and says where a broken file breaks.
public enum JSONReader {
    public static func parse(_ text: String) throws -> DataNode {
        var parser = Parser(bytes: Array(text.utf8))
        parser.skipSpace()
        let node = try parser.value(key: nil, depth: 0)
        parser.skipSpace()
        if parser.i < parser.bytes.count { throw parser.failure("Unexpected text after the end of the document") }
        return node
    }

    /// JSON Lines: one value per line, shown as an array.
    public static func parseLines(_ text: String) throws -> DataNode {
        var items: [DataNode] = []
        var lineNumber = 0
        // Not `separator: "\n"`: a Windows line break is one Character of its own.
        var nodes = 0
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            lineNumber += 1
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            var parser = Parser(bytes: Array(trimmed.utf8))
            parser.nodes = nodes
            do {
                let node = try parser.value(key: "\(items.count)", depth: 0)
                items.append(node)
                nodes = parser.nodes
            } catch let failure as ParseFailure {
                if failure.isLimit { throw failure }
                throw ParseFailure(message: failure.message, line: lineNumber, column: failure.column)
            }
        }
        return DataNode(key: nil, kind: .array, children: items)
    }

    struct Parser {
        let bytes: [UInt8]
        var i = 0
        var nodes = 0

        init(bytes: [UInt8]) {
            // Skip a UTF-8 BOM.
            if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { self.bytes = Array(bytes.dropFirst(3)) } else { self.bytes = bytes }
        }

        func failure(_ message: String) -> ParseFailure {
            var line = 1, column = 1
            for k in 0..<min(i, bytes.count) {
                if bytes[k] == 10 { line += 1; column = 1 } else if bytes[k] & 0xC0 != 0x80 { column += 1 }
            }
            return ParseFailure(message: message, line: line, column: column)
        }

        mutating func skipSpace() {
            while i < bytes.count {
                let c = bytes[i]
                if c == 32 || c == 9 || c == 10 || c == 13 { i += 1; continue }
                if c == 47, i + 1 < bytes.count {
                    if bytes[i + 1] == 47 { while i < bytes.count && bytes[i] != 10 { i += 1 }; continue }
                    if bytes[i + 1] == 42 {
                        i += 2
                        while i + 1 < bytes.count && !(bytes[i] == 42 && bytes[i + 1] == 47) { i += 1 }
                        i += 2
                        continue
                    }
                }
                break
            }
        }

        mutating func value(key: String?, depth: Int) throws -> DataNode {
            guard depth < ReadingLimits.maxDepth else { throw failure("Nested more than 160 levels deep") }
            nodes += 1
            if nodes > ReadingLimits.maxNodes { throw ReadingLimits.tooManyValues }
            skipSpace()
            guard i < bytes.count else { throw failure("Expected a value but the file ended") }
            switch bytes[i] {
            case 123: return try object(key: key, depth: depth)
            case 91: return try array(key: key, depth: depth)
            case 34: return DataNode(key: key, kind: .string, value: try string())
            case 116: try literal("true"); return DataNode(key: key, kind: .bool, value: "true")
            case 102: try literal("false"); return DataNode(key: key, kind: .bool, value: "false")
            case 110: try literal("null"); return DataNode(key: key, kind: .null)
            case 45, 48...57: return DataNode(key: key, kind: .number, value: try number())
            default:
                throw failure("Unexpected character “\(Character(UnicodeScalar(bytes[i])))”")
            }
        }

        mutating func literal(_ word: String) throws {
            let w = Array(word.utf8)
            guard i + w.count <= bytes.count, Array(bytes[i..<i + w.count]) == w else { throw failure("Expected “\(word)”") }
            i += w.count
        }

        mutating func object(key: String?, depth: Int) throws -> DataNode {
            i += 1
            var children: [DataNode] = []
            skipSpace()
            if i < bytes.count && bytes[i] == 125 { i += 1; return DataNode(key: key, kind: .object) }
            while true {
                skipSpace()
                guard i < bytes.count else { throw failure("The object isn't closed with “}”") }
                guard bytes[i] == 34 else {
                    if bytes[i] == 125 { throw failure("Trailing comma before “}”") }
                    throw failure("Expected a key in double quotes")
                }
                let name = try string()
                skipSpace()
                guard i < bytes.count, bytes[i] == 58 else { throw failure("Expected “:” after the key “\(name)”") }
                i += 1
                children.append(try value(key: name, depth: depth + 1))
                skipSpace()
                guard i < bytes.count else { throw failure("The object isn't closed with “}”") }
                if bytes[i] == 44 { i += 1; continue }
                if bytes[i] == 125 { i += 1; break }
                throw failure("Expected “,” or “}”")
            }
            return DataNode(key: key, kind: .object, children: children)
        }

        mutating func array(key: String?, depth: Int) throws -> DataNode {
            i += 1
            var children: [DataNode] = []
            skipSpace()
            if i < bytes.count && bytes[i] == 93 { i += 1; return DataNode(key: key, kind: .array) }
            while true {
                skipSpace()
                if i < bytes.count && bytes[i] == 93 { throw failure("Trailing comma before “]”") }
                children.append(try value(key: "\(children.count)", depth: depth + 1))
                skipSpace()
                guard i < bytes.count else { throw failure("The array isn't closed with “]”") }
                if bytes[i] == 44 { i += 1; continue }
                if bytes[i] == 93 { i += 1; break }
                throw failure("Expected “,” or “]”")
            }
            return DataNode(key: key, kind: .array, children: children)
        }

        mutating func string() throws -> String {
            let start = i
            i += 1
            var out = [UInt8]()
            var simple = true
            while i < bytes.count {
                let c = bytes[i]
                if c == 34 {
                    i += 1
                    if simple { return String(decoding: bytes[(start + 1)..<(i - 1)], as: UTF8.self) }
                    return String(decoding: out, as: UTF8.self)
                }
                if c == 10 { throw failure("A string runs past the end of the line") }
                if c == 92 {
                    if simple { out.append(contentsOf: bytes[(start + 1)..<i]); simple = false }
                    i += 1
                    guard i < bytes.count else { break }
                    switch bytes[i] {
                    case 110: out.append(10)
                    case 116: out.append(9)
                    case 114: out.append(13)
                    case 98: out.append(8)
                    case 102: out.append(12)
                    case 117:
                        guard i + 4 < bytes.count, let code = UInt32(String(decoding: bytes[(i + 1)...(i + 4)], as: UTF8.self), radix: 16) else {
                            throw failure("Bad \\u escape")
                        }
                        i += 4
                        var scalarValue = code
                        if code >= 0xD800 && code < 0xDC00, i + 6 < bytes.count, bytes[i + 1] == 92, bytes[i + 2] == 117,
                           let low = UInt32(String(decoding: bytes[(i + 3)...(i + 6)], as: UTF8.self), radix: 16), low >= 0xDC00 && low < 0xE000 {
                            scalarValue = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                            i += 6
                        }
                        let scalar = UnicodeScalar(scalarValue) ?? "\u{FFFD}"
                        out.append(contentsOf: Array(String(Character(scalar)).utf8))
                    default: out.append(bytes[i])
                    }
                    i += 1
                    continue
                }
                if !simple { out.append(c) }
                i += 1
            }
            throw failure("A string isn't closed with a double quote")
        }

        mutating func number() throws -> String {
            let start = i
            if bytes[i] == 45 { i += 1 }
            while i < bytes.count, (48...57).contains(bytes[i]) || bytes[i] == 46 || bytes[i] == 101 || bytes[i] == 69 || bytes[i] == 43 || bytes[i] == 45 { i += 1 }
            let text = String(decoding: bytes[start..<i], as: UTF8.self)
            guard Double(text) != nil else { throw failure("“\(text)” isn't a number") }
            return text
        }
    }
}

/// Writes a data tree back out as tidy, indented JSON.
public enum JSONWriter {
    public static func format(_ node: DataNode, indent: String = "  ") -> String {
        var out = ""
        write(node, into: &out, level: 0, indent: indent, limit: .max)
        return out
    }

    /// The same, or nil if the result would pass `limit` bytes: indenting a small, deeply nested
    /// file can make it a hundred times longer.
    public static func format(_ node: DataNode, limit: Int) -> String? {
        var out = ""
        write(node, into: &out, level: 0, indent: "  ", limit: limit)
        return out.utf8.count > limit ? nil : out
    }

    private static func write(_ node: DataNode, into out: inout String, level: Int, indent: String, limit: Int) {
        guard out.utf8.count <= limit else { return }
        switch node.kind {
        case .object, .element:
            if node.children.isEmpty { out += "{}"; return }
            out += "{\n"
            for (k, child) in node.children.enumerated() {
                out += String(repeating: indent, count: level + 1)
                out += quote(child.key ?? "")
                out += ": "
                write(child, into: &out, level: level + 1, indent: indent, limit: limit)
                out += k == node.children.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: indent, count: level) + "}"
        case .array:
            if node.children.isEmpty { out += "[]"; return }
            out += "[\n"
            for (k, child) in node.children.enumerated() {
                out += String(repeating: indent, count: level + 1)
                write(child, into: &out, level: level + 1, indent: indent, limit: limit)
                out += k == node.children.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: indent, count: level) + "]"
        case .null: out += "null"
        case .bool, .number: out += node.value ?? "null"
        default: out += quote(node.value ?? "")
        }
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) } else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    }
}
