import Foundation
import Synchronization

/// What a run of source text is. Themes give each kind a colour (or none).
public enum TokenKind: UInt8, Sendable, CaseIterable {
    case plain
    case keyword
    case type
    case string
    case number
    case comment
    case function
    case attribute
    case preprocessor
    case tag
    case attributeName
    case variable
    case constant
    case heading
    case emphasis
    case link
    case inserted
    case deleted
    case meta
}

/// A coloured run, in UTF-16 offsets so it maps straight onto `NSAttributedString` ranges.
public struct Token: Sendable, Equatable {
    public var location: Int
    public var length: Int
    public var kind: TokenKind

    public init(location: Int, length: Int, kind: TokenKind) {
        self.location = location
        self.length = length
        self.kind = kind
    }

    public var range: NSRange { NSRange(location: location, length: length) }
}

/// A single-pass, table-driven scanner. It doesn't build a syntax tree: it recognises comments,
/// strings, numbers, words and a few shapes per language, which is what a preview needs, and it
/// stays linear in the length of the file.
public enum Highlighter {
    public static func tokens(for text: String, language: Language) -> [Token] {
        let units = Array(text.utf16)
        return tokens(units: units, language: language)
    }

    public static func tokens(units: [UInt16], language: Language) -> [Token] {
        var scanner = Scanner(units: units, language: language)
        scanner.tokens.reserveCapacity(units.count / 6)
        switch language.mode {
        case .plain: return []
        case .generic: scanner.scanGeneric(from: 0, to: units.count)
        case .markup: scanner.scanMarkup(from: 0, to: units.count)
        case .css: scanner.scanCSS(from: 0, to: units.count)
        case .diff: scanner.scanDiff()
        case .ini: scanner.scanINI()
        case .markdown: scanner.scanMarkdown()
        case .yaml: scanner.scanYAML()
        case .toml: scanner.scanTOML()
        case .json: scanner.scanJSON()
        }
        return scanner.tokens
    }
}

// MARK: - Character classes

@inline(__always) private func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
@inline(__always) private func isHexDigit(_ c: UInt16) -> Bool { isDigit(c) || (c >= 65 && c <= 70) || (c >= 97 && c <= 102) }
@inline(__always) private func isLetter(_ c: UInt16) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c > 127 }
@inline(__always) private func isUpper(_ c: UInt16) -> Bool { c >= 65 && c <= 90 }
@inline(__always) private func isSpace(_ c: UInt16) -> Bool { c == 32 || c == 9 }
@inline(__always) private func isNewline(_ c: UInt16) -> Bool { c == 10 || c == 13 }

private let LF: UInt16 = 10
private let QUOTE: UInt16 = 34
private let APOS: UInt16 = 39
private let BACKSLASH: UInt16 = 92
private let SLASH: UInt16 = 47
private let STAR: UInt16 = 42
private let HASH: UInt16 = 35
private let LT: UInt16 = 60
private let GT: UInt16 = 62
private let EQ: UInt16 = 61
private let COLON: UInt16 = 58
private let LPAREN: UInt16 = 40
private let LBRACE: UInt16 = 123
private let RBRACE: UInt16 = 125
private let LBRACKET: UInt16 = 91
private let RBRACKET: UInt16 = 93
private let DOT: UInt16 = 46
private let DASH: UInt16 = 45
private let AMP: UInt16 = 38
private let SEMI: UInt16 = 59
private let COMMA: UInt16 = 44
private let PLUS: UInt16 = 43

/// A language's rules in the form the scanner uses. Made once per language: a page with thousands
/// of short scripts, or a notebook with thousands of cells, starts a scan for each.
private final class LanguageTables: Sendable {
    let lineCommentUnits: [[UInt16]]
    let blockCommentUnits: [([UInt16], [UInt16])]
    let stringUnits: [(open: [UInt16], close: [UInt16], escape: UInt16?, multiline: Bool)]
    let extras: Set<UInt16>
    let variablePrefixes: Set<UInt16>
    let wordTable: [UInt64: [WordEntry]]

    struct WordEntry {
        let units: [UInt16]
        let kind: TokenKind
    }

    /// FNV-1a over UTF-16 code units, lower-casing ASCII when the language ignores case.
    static func hash(_ units: ArraySlice<UInt16>, fold: Bool) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for var u in units {
            if fold && u >= 65 && u <= 90 { u += 32 }
            h = (h ^ UInt64(u)) &* 0x100000001b3
        }
        return h
    }

    private static let made = Mutex<[String: LanguageTables]>([:])

    static func tables(for language: Language) -> LanguageTables {
        if let known = made.withLock({ $0[language.id] }) { return known }
        let tables = LanguageTables(language)
        made.withLock { $0[language.id] = tables }
        return tables
    }

    private init(_ language: Language) {
        lineCommentUnits = language.lineComments.map { Array($0.utf16) }
        blockCommentUnits = language.blockComments.map { (Array($0.open.utf16), Array($0.close.utf16)) }
        stringUnits = language.strings.map { rule in
            (Array(rule.open.utf16), Array(rule.close.utf16), rule.escape.flatMap { $0.utf16.first }, rule.multiline)
        }
        extras = Set(language.identifierExtras.compactMap { $0.utf16.first })
        var table: [UInt64: [WordEntry]] = [:]
        // Later sets lose to earlier ones: keyword, then literal, then type, then builtin.
        for (words, kind) in [(language.builtins, TokenKind.function), (language.types, .type), (language.literals, .constant), (language.keywords, .keyword)] {
            for word in words {
                let units = Array(word.utf16)
                let hash = LanguageTables.hash(units[...], fold: language.caseInsensitive)
                var bucket = table[hash, default: []]
                bucket.removeAll { $0.units == units }
                bucket.append(WordEntry(units: units, kind: kind))
                table[hash] = bucket
            }
        }
        wordTable = table
        variablePrefixes = Set(language.variablePrefixes.compactMap { $0.utf16.first })
    }
}

private struct Scanner {
    let units: [UInt16]
    let language: Language
    var tokens: [Token] = []
    let lineCommentUnits: [[UInt16]]
    let blockCommentUnits: [([UInt16], [UInt16])]
    let stringUnits: [(open: [UInt16], close: [UInt16], escape: UInt16?, multiline: Bool)]
    let extras: Set<UInt16>
    let variablePrefixes: Set<UInt16>
    let wordTable: [UInt64: [LanguageTables.WordEntry]]

    init(units: [UInt16], language: Language) {
        self.units = units
        self.language = language
        let tables = LanguageTables.tables(for: language)
        lineCommentUnits = tables.lineCommentUnits
        blockCommentUnits = tables.blockCommentUnits
        stringUnits = tables.stringUnits
        extras = tables.extras
        variablePrefixes = tables.variablePrefixes
        wordTable = tables.wordTable
    }

    /// What the word table says a word is, without making a String.
    func lookup(_ start: Int, _ end: Int) -> TokenKind? {
        let slice = units[start..<end]
        guard let bucket = wordTable[LanguageTables.hash(slice, fold: language.caseInsensitive)] else { return nil }
        for entry in bucket where entry.units.count == end - start {
            var same = true
            for k in 0..<entry.units.count {
                var a = slice[start + k]
                if language.caseInsensitive && a >= 65 && a <= 90 { a += 32 }
                if a != entry.units[k] { same = false; break }
            }
            if same { return entry.kind }
        }
        return nil
    }

    mutating func emit(_ start: Int, _ end: Int, _ kind: TokenKind) {
        guard end > start, kind != .plain else { return }
        if let last = tokens.last, last.kind == kind, last.location + last.length == start {
            tokens[tokens.count - 1].length += end - start
        } else {
            tokens.append(Token(location: start, length: end - start, kind: kind))
        }
    }

    @inline(__always) func matches(_ pattern: [UInt16], at i: Int) -> Bool {
        guard i + pattern.count <= units.count else { return false }
        for k in 0..<pattern.count where units[i + k] != pattern[k] { return false }
        return true
    }

    func matchesCaseInsensitive(_ pattern: [UInt16], at i: Int) -> Bool {
        guard i + pattern.count <= units.count else { return false }
        for k in 0..<pattern.count {
            var a = units[i + k], b = pattern[k]
            if a >= 65 && a <= 90 { a += 32 }
            if b >= 65 && b <= 90 { b += 32 }
            if a != b { return false }
        }
        return true
    }

    func endOfLine(from i: Int) -> Int {
        var j = i
        while j < units.count && units[j] != LF && units[j] != 13 { j += 1 }
        return j
    }

    func isAtLineStart(_ i: Int) -> Bool {
        var j = i - 1
        while j >= 0 && isSpace(units[j]) { j -= 1 }
        return j < 0 || units[j] == LF || units[j] == 13
    }

    func word(from start: Int, to end: Int) -> String {
        String(utf16CodeUnits: Array(units[start..<end]), count: end - start)
    }

    func nextNonSpace(from i: Int, limit: Int) -> Int {
        var j = i
        while j < limit && isSpace(units[j]) { j += 1 }
        return j
    }

    // MARK: Pieces shared by the scanners

    /// Scans a string literal that starts at `i` and returns where it ends.
    func stringEnd(from i: Int, open: [UInt16], close: [UInt16], escape: UInt16?, multiline: Bool, limit: Int) -> Int {
        var j = i + open.count
        while j < limit {
            let c = units[j]
            if let escape, c == escape { j += 2; continue }
            if !multiline && (c == LF || c == 13) { return j }
            if matches(close, at: j) { return j + close.count }
            j += 1
        }
        return limit
    }

    func numberEnd(from i: Int, limit: Int) -> Int {
        // A minus sign can be the last character of a file.
        guard i < limit else { return limit }
        var j = i
        if units[j] == 48, j + 1 < limit, [120, 88, 98, 66, 111, 79].contains(units[j + 1]) {
            j += 2
            while j < limit && (isHexDigit(units[j]) || units[j] == 95) { j += 1 }
        } else {
            while j < limit && (isDigit(units[j]) || units[j] == 95) { j += 1 }
            if j + 1 < limit && units[j] == DOT && isDigit(units[j + 1]) {
                j += 1
                while j < limit && (isDigit(units[j]) || units[j] == 95) { j += 1 }
            }
            if j < limit && (units[j] == 101 || units[j] == 69) {
                var k = j + 1
                if k < limit && (units[k] == PLUS || units[k] == DASH) { k += 1 }
                if k < limit && isDigit(units[k]) {
                    j = k
                    while j < limit && isDigit(units[j]) { j += 1 }
                }
            }
        }
        // Suffixes such as 10u, 1.5f, 100L, 3i64.
        while j < limit && (isLetter(units[j]) || isDigit(units[j])) && units[j] < 128 { j += 1 }
        return j
    }

    func identifierEnd(from i: Int, limit: Int) -> Int {
        var j = i + 1
        while j < limit {
            let c = units[j]
            if isLetter(c) || isDigit(c) || extras.contains(c) { j += 1 } else { break }
        }
        return j
    }

    mutating func classifyWord(start: Int, end: Int, limit: Int) {
        let known = lookup(start, end)
        if let known, known != .function { emit(start, end, known); return }
        let next = nextNonSpace(from: end, limit: limit)
        if known == .function || (next < limit && units[next] == LPAREN) {
            emit(start, end, .function)
            return
        }
        if language.capitalizedAreTypes && isUpper(units[start]) {
            var allCaps = end - start > 1
            for k in start..<end where !(isUpper(units[k]) || isDigit(units[k]) || units[k] == 95) { allCaps = false; break }
            emit(start, end, allCaps ? .constant : .type)
        }
    }

    // MARK: Generic

    mutating func scanGeneric(from start: Int, to limit: Int) {
        var i = start
        // A #! line is a comment.
        if start == 0, limit > 1, units[0] == HASH, units[1] == 33 {
            i = endOfLine(from: 0)
            emit(0, i, .comment)
        }
        let atStartOnly = language.lineCommentsOnlyAtLineStart
        outer: while i < limit {
            let c = units[i]
            if c == LF || isSpace(c) || c == 13 { i += 1; continue }

            // Preprocessor directive at the start of a line.
            if let p = language.preprocessorPrefix?.utf16.first, c == p, isAtLineStart(i),
               i + 1 < limit, isLetter(units[i + 1]) {
                var j = endOfLine(from: i)
                while j > i, j < limit, units[j - 1] == BACKSLASH { j = endOfLine(from: j + 1) }
                // Swift and Rust attributes (#available, #[derive]) are short; keep them to the word.
                if language.id == "swift" || language.id == "rust" {
                    j = identifierEnd(from: i + 1, limit: limit)
                }
                emit(i, min(j, limit), .preprocessor)
                i = min(j, limit)
                continue
            }
            if language.id == "rust", c == HASH, i + 1 < limit, units[i + 1] == LBRACKET || units[i + 1] == 33 {
                var j = i
                while j < limit && units[j] != RBRACKET && units[j] != LF { j += 1 }
                emit(i, min(j + 1, limit), .attribute)
                i = min(j + 1, limit)
                continue
            }

            for (open, close) in blockCommentUnits where matches(open, at: i) {
                var depth = 1
                var j = i + open.count
                while j < limit {
                    if language.nestedComments && matches(open, at: j) { depth += 1; j += open.count; continue }
                    if matches(close, at: j) {
                        depth -= 1
                        j += close.count
                        if depth == 0 { break }
                        continue
                    }
                    j += 1
                }
                emit(i, min(j, limit), .comment)
                i = min(j, limit)
                continue outer
            }

            for pattern in lineCommentUnits where (language.caseInsensitive ? matchesCaseInsensitive(pattern, at: i) : matches(pattern, at: i)) {
                if atStartOnly && !isAtLineStart(i) { continue }
                let j = endOfLine(from: i)
                emit(i, j, .comment)
                i = j
                continue outer
            }

            for rule in stringUnits where matches(rule.open, at: i) {
                // A prefix letter such as r" or b" must not be the end of a longer word.
                if rule.open.count > 1, isLetter(rule.open[0]), i > 0, isLetter(units[i - 1]) || isDigit(units[i - 1]) { continue }
                // Rust lifetimes and Haskell primes are not strings.
                if rule.open == [APOS], language.id == "rust" || language.id == "haskell" || language.id == "ocaml",
                   i + 2 < limit, isLetter(units[i + 1]), units[i + 2] != APOS, units[i + 1] != BACKSLASH {
                    continue
                }
                let j = stringEnd(from: i, open: rule.open, close: rule.close, escape: rule.escape, multiline: rule.multiline, limit: limit)
                emit(i, j, .string)
                i = j
                continue outer
            }

            if isDigit(c) || (c == DOT && i + 1 < limit && isDigit(units[i + 1]) && !(i > 0 && isLetter(units[i - 1]))) {
                if i > 0 && (isLetter(units[i - 1]) || extras.contains(units[i - 1])) {
                    i += 1
                    continue
                }
                let j = numberEnd(from: i, limit: limit)
                emit(i, j, .number)
                i = j
                continue
            }

            if let a = language.attributePrefix?.utf16.first, c == a, i + 1 < limit, isLetter(units[i + 1]) {
                let j = identifierEnd(from: i + 1, limit: limit)
                emit(i, j, .attribute)
                i = j
                continue
            }

            if variablePrefixes.contains(c), i + 1 < limit {
                let n = units[i + 1]
                if isLetter(n) || (c == 36 && (n == LBRACE || isDigit(n) || n == 64 || n == 35 || n == 63 || n == 42)) {
                    var j: Int
                    if n == LBRACE {
                        j = i + 2
                        while j < limit && units[j] != RBRACE && units[j] != LF { j += 1 }
                        j = min(j + 1, limit)
                    } else if !isLetter(n) {
                        j = i + 2
                    } else {
                        j = identifierEnd(from: i + 1, limit: limit)
                    }
                    // LaTeX commands, Clojure :keywords, Lisp 'quotes all read as variables.
                    emit(i, j, language.id == "latex" ? .keyword : .variable)
                    i = j
                    continue
                }
            }

            if isLetter(c) || extras.contains(c) {
                let j = identifierEnd(from: i, limit: limit)
                classifyWord(start: i, end: j, limit: limit)
                i = j
                continue
            }
            i += 1
        }
    }

    // MARK: Markup (HTML, XML)

    mutating func scanMarkup(from start: Int, to limit: Int) {
        var i = start
        let commentOpen = Array("<!--".utf16), commentClose = Array("-->".utf16)
        let cdataOpen = Array("<![CDATA[".utf16), cdataClose = Array("]]>".utf16)
        let piOpen = Array("<?".utf16), piClose = Array("?>".utf16)
        while i < limit {
            let c = units[i]
            if c == LT {
                if matches(commentOpen, at: i) {
                    let j = find(commentClose, from: i + 4, limit: limit)
                    emit(i, j, .comment); i = j; continue
                }
                if matches(cdataOpen, at: i) {
                    let j = find(cdataClose, from: i + 9, limit: limit)
                    emit(i, j, .string); i = j; continue
                }
                if matches(piOpen, at: i) {
                    let j = find(piClose, from: i + 2, limit: limit)
                    emit(i, j, .meta); i = j; continue
                }
                if i + 1 < limit && units[i + 1] == 33 { // <!DOCTYPE
                    var j = i
                    while j < limit && units[j] != GT { j += 1 }
                    emit(i, min(j + 1, limit), .meta); i = min(j + 1, limit); continue
                }
                var j = i + 1
                let closing = j < limit && units[j] == SLASH
                if closing { j += 1 }
                guard j < limit, isLetter(units[j]) else { i += 1; continue }
                var nameEnd = j
                while nameEnd < limit, isLetter(units[nameEnd]) || isDigit(units[nameEnd]) || units[nameEnd] == DASH || units[nameEnd] == COLON || units[nameEnd] == DOT { nameEnd += 1 }
                let tagName = word(from: j, to: nameEnd).lowercased()
                emit(i, nameEnd, .tag)
                // Attributes up to '>'.
                var k = nameEnd
                while k < limit && units[k] != GT {
                    let a = units[k]
                    if a == QUOTE || a == APOS {
                        var e = k + 1
                        while e < limit && units[e] != a { e += 1 }
                        emit(k, min(e + 1, limit), .string)
                        k = min(e + 1, limit)
                        continue
                    }
                    if isLetter(a) || a == 64 || a == COLON {
                        var e = k + 1
                        while e < limit, isLetter(units[e]) || isDigit(units[e]) || units[e] == DASH || units[e] == COLON || units[e] == DOT { e += 1 }
                        emit(k, e, .attributeName)
                        k = e
                        continue
                    }
                    if a == LT { break }
                    k += 1
                }
                let tagEnd = min(k + 1, limit)
                emit(k, tagEnd, .tag)
                i = tagEnd
                // Embedded script and style.
                if !closing, tagName == "script" || tagName == "style" {
                    let endTag = Array("</\(tagName)".utf16)
                    var e = i
                    while e < limit && !matchesCaseInsensitive(endTag, at: e) { e += 1 }
                    if let inner = Language.named(tagName == "script" ? "javascript" : "css") {
                        var sub = Scanner(units: units, language: inner)
                        if inner.mode == .css { sub.scanCSS(from: i, to: e) } else { sub.scanGeneric(from: i, to: e) }
                        for t in sub.tokens { emit(t.location, t.location + t.length, t.kind) }
                    }
                    i = e
                }
                continue
            }
            if c == AMP {
                var j = i + 1
                while j < limit && j - i < 12 && (isLetter(units[j]) || isDigit(units[j]) || units[j] == HASH) { j += 1 }
                if j < limit && units[j] == SEMI && j > i + 1 { emit(i, j + 1, .constant); i = j + 1; continue }
            }
            i += 1
        }
    }

    func find(_ pattern: [UInt16], from i: Int, limit: Int) -> Int {
        var j = i
        while j < limit {
            if matches(pattern, at: j) { return j + pattern.count }
            j += 1
        }
        return limit
    }

    // MARK: CSS, SCSS, Less

    mutating func scanCSS(from start: Int, to limit: Int) {
        var i = start
        var depth = 0
        let blockOpen = Array("/*".utf16), blockClose = Array("*/".utf16)
        let lineComment = Array("//".utf16)
        let allowLineComments = !language.lineComments.isEmpty
        while i < limit {
            let c = units[i]
            if matches(blockOpen, at: i) {
                let j = find(blockClose, from: i + 2, limit: limit)
                emit(i, j, .comment); i = j; continue
            }
            if allowLineComments && matches(lineComment, at: i) && !(i > 0 && units[i - 1] == COLON) {
                let j = endOfLine(from: i)
                emit(i, j, .comment); i = j; continue
            }
            if c == QUOTE || c == APOS {
                let j = stringEnd(from: i, open: [c], close: [c], escape: BACKSLASH, multiline: false, limit: limit)
                emit(i, j, .string); i = j; continue
            }
            if c == LBRACE { depth += 1; i += 1; continue }
            if c == RBRACE { depth = max(0, depth - 1); i += 1; continue }
            if c == 64, i + 1 < limit, isLetter(units[i + 1]) { // @media, @import, or a Less variable
                var j = i + 1
                while j < limit && (isLetter(units[j]) || isDigit(units[j]) || units[j] == DASH) { j += 1 }
                emit(i, j, variablePrefixes.contains(64) && depth > 0 ? .variable : .keyword); i = j; continue
            }
            if c == 36, variablePrefixes.contains(36), i + 1 < limit, isLetter(units[i + 1]) {
                var j = i + 1
                while j < limit && (isLetter(units[j]) || isDigit(units[j]) || units[j] == DASH) { j += 1 }
                emit(i, j, .variable); i = j; continue
            }
            if c == HASH && depth > 0, i + 1 < limit, isHexDigit(units[i + 1]) {
                var j = i + 1
                while j < limit && isHexDigit(units[j]) { j += 1 }
                emit(i, j, .number); i = j; continue
            }
            if isDigit(c) || (c == DOT && i + 1 < limit && isDigit(units[i + 1])) {
                if i > 0 && (isLetter(units[i - 1]) || units[i - 1] == DASH && i > 1 && isLetter(units[i - 2])) { i += 1; continue }
                var j = numberEnd(from: i, limit: limit)
                while j < limit && (isLetter(units[j]) || units[j] == 37) { j += 1 }
                emit(i, j, .number); i = j; continue
            }
            if c == 33 && matchesCaseInsensitive(Array("!important".utf16), at: i) {
                emit(i, i + 10, .keyword); i += 10; continue
            }
            if isLetter(c) || c == DASH || ((c == DOT || c == HASH) && depth == 0) {
                var j = i + 1
                while j < limit && (isLetter(units[j]) || isDigit(units[j]) || units[j] == DASH) { j += 1 }
                let next = nextNonSpace(from: j, limit: limit)
                if depth > 0 || language.id != "css" {
                    if next < limit && units[next] == COLON && !(c == DOT || c == HASH) {
                        // property: value
                        var after = next + 1
                        while after < limit && isSpace(units[after]) { after += 1 }
                        let looksLikeSelector = after < limit && isLetter(units[after]) && depth == 0
                        emit(i, j, looksLikeSelector ? .tag : .attributeName)
                    } else if next < limit && units[next] == LPAREN {
                        emit(i, j, .function)
                    } else if c == DOT || c == HASH {
                        emit(i, j, .type)
                    } else if depth == 0 {
                        emit(i, j, .tag)
                    }
                } else {
                    emit(i, j, c == DOT || c == HASH ? .type : .tag)
                }
                i = j
                continue
            }
            i += 1
        }
    }

    // MARK: Line-based scanners

    mutating func forEachLine(_ body: (inout Scanner, Int, Int) -> Void) {
        var i = 0
        while i <= units.count {
            let end = endOfLine(from: i)
            body(&self, i, end)
            if end >= units.count { break }
            i = end + 1
            if units[end] == 13, i < units.count, units[i] == LF { i += 1 }
        }
    }

    mutating func scanDiff() {
        forEachLine { s, start, end in
            guard end > start else { return }
            let c = s.units[start]
            let line = s.word(from: start, to: min(end, start + 4))
            if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("diff") || line.hasPrefix("inde") {
                s.emit(start, end, .heading)
            } else if line.hasPrefix("@@") {
                s.emit(start, end, .meta)
            } else if c == PLUS {
                s.emit(start, end, .inserted)
            } else if c == DASH {
                s.emit(start, end, .deleted)
            }
        }
    }

    mutating func scanINI() {
        forEachLine { s, start, end in
            var i = start
            while i < end && isSpace(s.units[i]) { i += 1 }
            guard i < end else { return }
            let c = s.units[i]
            if c == SEMI || c == HASH || (c == SLASH && i + 1 < end && s.units[i + 1] == SLASH) {
                s.emit(i, end, .comment); return
            }
            if c == LBRACKET {
                var j = i
                while j < end && s.units[j] != RBRACKET { j += 1 }
                s.emit(i, min(j + 1, end), .type); return
            }
            if c == QUOTE { // .strings files: "key" = "value";
                let j = s.stringEnd(from: i, open: [QUOTE], close: [QUOTE], escape: BACKSLASH, multiline: false, limit: end)
                s.emit(i, j, .attributeName)
                var k = j
                while k < end && s.units[k] != QUOTE { k += 1 }
                if k < end { s.emit(k, s.stringEnd(from: k, open: [QUOTE], close: [QUOTE], escape: BACKSLASH, multiline: false, limit: end), .string) }
                return
            }
            var j = i
            while j < end && s.units[j] != EQ && s.units[j] != COLON { j += 1 }
            guard j < end else { return }
            var keyEnd = j
            while keyEnd > i && isSpace(s.units[keyEnd - 1]) { keyEnd -= 1 }
            s.emit(i, keyEnd, .attributeName)
            var v = j + 1
            while v < end && isSpace(s.units[v]) { v += 1 }
            guard v < end else { return }
            let value = s.word(from: v, to: end).trimmingCharacters(in: .whitespaces).lowercased()
            if ["true", "false", "yes", "no", "on", "off"].contains(value) {
                s.emit(v, end, .constant)
            } else if Double(value) != nil {
                s.emit(v, end, .number)
            } else if s.units[v] == QUOTE || s.units[v] == APOS {
                s.emit(v, end, .string)
            } else {
                // $(VARIABLE) and ${VARIABLE} inside values.
                var k = v
                while k < end {
                    if s.units[k] == 36, k + 1 < end, s.units[k + 1] == LPAREN || s.units[k + 1] == LBRACE {
                        let close: UInt16 = s.units[k + 1] == LPAREN ? 41 : RBRACE
                        var e = k + 2
                        while e < end && s.units[e] != close { e += 1 }
                        s.emit(k, min(e + 1, end), .variable)
                        k = e
                    }
                    k += 1
                }
            }
        }
    }

    mutating func scanMarkdown() {
        var inFence = false
        var fenceMarker: UInt16 = 96
        forEachLine { s, start, end in
            var i = start
            while i < end && isSpace(s.units[i]) && i - start < 4 { i += 1 }
            let isFence = i + 2 < end && (s.units[i] == 96 || s.units[i] == 126) && s.units[i + 1] == s.units[i] && s.units[i + 2] == s.units[i]
            if inFence {
                s.emit(start, end, .string)
                if isFence && s.units[i] == fenceMarker { inFence = false }
                return
            }
            if isFence {
                inFence = true
                fenceMarker = s.units[i]
                s.emit(start, end, .meta)
                return
            }
            guard i < end else { return }
            let c = s.units[i]
            if c == HASH { s.emit(start, end, .heading); return }
            if c == GT { s.emit(start, end, .comment); return }
            if (c == DASH || c == STAR || c == PLUS) && i + 1 < end && isSpace(s.units[i + 1]) {
                s.emit(i, i + 1, .keyword)
                i += 1
            } else if isDigit(c) {
                var j = i
                while j < end && isDigit(s.units[j]) { j += 1 }
                if j < end && (s.units[j] == DOT || s.units[j] == 41) { s.emit(i, j + 1, .keyword); i = j + 1 }
            }
            // Inline code, emphasis and links.
            var closing = i // the next "]", looked up again only once it is passed
            while i < end {
                let u = s.units[i]
                if u == 96 {
                    var j = i + 1
                    while j < end && s.units[j] != 96 { j += 1 }
                    s.emit(i, min(j + 1, end), .string); i = j + 1; continue
                }
                if u == STAR || u == 95 {
                    let double = i + 1 < end && s.units[i + 1] == u
                    let width = double ? 2 : 1
                    var j = i + width
                    while j < end && s.units[j] != u { j += 1 }
                    if j < end && j > i + width && !isSpace(s.units[i + width]) {
                        s.emit(i, min(j + width, end), .emphasis); i = j + width; continue
                    }
                }
                if u == LBRACKET {
                    closing = max(closing, i + 1)
                    while closing < end && s.units[closing] != RBRACKET { closing += 1 }
                    let j = closing
                    if j + 1 < end && s.units[j + 1] == LPAREN {
                        var k = j + 2
                        while k < end && s.units[k] != 41 { k += 1 }
                        s.emit(i, min(k + 1, end), .link); i = k + 1; continue
                    }
                }
                i += 1
            }
        }
    }

    mutating func scanYAML() {
        var blockIndent = -1
        forEachLine { s, start, end in
            var i = start
            while i < end && isSpace(s.units[i]) { i += 1 }
            let indent = i - start
            if blockIndent >= 0 {
                if i == end || indent > blockIndent { s.emit(start, end, .string); return }
                blockIndent = -1
            }
            guard i < end else { return }
            if s.units[i] == HASH { s.emit(i, end, .comment); return }
            if s.matches(Array("---".utf16), at: i) || s.matches(Array("...".utf16), at: i) { s.emit(i, end, .meta); return }
            if s.units[i] == DASH, i + 1 < end, isSpace(s.units[i + 1]) {
                s.emit(i, i + 1, .keyword)
                i += 2
                while i < end && isSpace(s.units[i]) { i += 1 }
            }
            // key:
            var j = i
            var inQuote: UInt16 = 0
            while j < end {
                let u = s.units[j]
                if inQuote != 0 { if u == inQuote { inQuote = 0 } } else if u == QUOTE || u == APOS { inQuote = u }
                else if u == COLON && (j + 1 == end || isSpace(s.units[j + 1])) { break }
                else if u == HASH && j > i && isSpace(s.units[j - 1]) { j = end; break }
                j += 1
            }
            var valueStart = i
            if j < end {
                s.emit(i, j, .attributeName)
                valueStart = j + 1
            }
            s.yamlValue(from: valueStart, to: end, blockIndent: &blockIndent, indent: indent)
        }
    }

    mutating func yamlValue(from start: Int, to end: Int, blockIndent: inout Int, indent: Int) {
        var i = start
        while i < end && isSpace(units[i]) { i += 1 }
        guard i < end else { return }
        let c = units[i]
        if c == 124 || c == GT { // | or > block scalars
            emit(i, end, .meta)
            blockIndent = indent
            return
        }
        if c == AMP || c == STAR {
            var j = i + 1
            while j < end && !isSpace(units[j]) { j += 1 }
            emit(i, j, .variable)
            i = j
            while i < end && isSpace(units[i]) { i += 1 }
            guard i < end else { return }
        }
        if units[i] == HASH { emit(i, end, .comment); return }
        if units[i] == 33 { // !!tag
            var j = i
            while j < end && !isSpace(units[j]) { j += 1 }
            emit(i, j, .type)
            i = j
            while i < end && isSpace(units[i]) { i += 1 }
            guard i < end else { return }
        }
        if units[i] == QUOTE || units[i] == APOS {
            let q = units[i]
            let j = stringEnd(from: i, open: [q], close: [q], escape: q == QUOTE ? BACKSLASH : nil, multiline: false, limit: end)
            emit(i, j, .string)
            commentAfter(j, end)
            return
        }
        // Plain scalar up to a comment.
        var j = i
        while j < end && !(units[j] == HASH && j > i && isSpace(units[j - 1])) { j += 1 }
        var valueEnd = j
        while valueEnd > i && isSpace(units[valueEnd - 1]) { valueEnd -= 1 }
        let value = word(from: i, to: valueEnd)
        let lower = value.lowercased()
        if ["true", "false", "yes", "no", "on", "off", "null", "~"].contains(lower) {
            emit(i, valueEnd, .constant)
        } else if Double(value.replacingOccurrences(of: "_", with: "")) != nil {
            emit(i, valueEnd, .number)
        } else if units[i] != LBRACE && units[i] != LBRACKET {
            emit(i, valueEnd, .string)
        }
        if j < end { emit(j, end, .comment) }
    }

    mutating func commentAfter(_ from: Int, _ end: Int) {
        var k = from
        while k < end && units[k] != HASH { k += 1 }
        if k < end { emit(k, end, .comment) }
    }

    mutating func scanTOML() {
        let triple = Array("\"\"\"".utf16), tripleApos = Array("'''".utf16)
        var i = 0
        let limit = units.count
        var lineStart = true
        var expectKey = true
        var bracketDepth = 0
        while i < limit {
            let c = units[i]
            if c == LF { lineStart = true; expectKey = bracketDepth == 0; i += 1; continue }
            if isSpace(c) || c == 13 { i += 1; continue }
            if c == HASH { let j = endOfLine(from: i); emit(i, j, .comment); i = j; continue }
            if lineStart && c == LBRACKET {
                let j = endOfLine(from: i)
                var e = i
                while e < j && units[e] != RBRACKET { e += 1 }
                if e + 1 < j && units[e + 1] == RBRACKET { e += 1 }
                emit(i, min(e + 1, j), .type)
                i = min(e + 1, j)
                lineStart = false
                continue
            }
            lineStart = false
            if matches(triple, at: i) {
                let j = stringEnd(from: i, open: triple, close: triple, escape: BACKSLASH, multiline: true, limit: limit)
                emit(i, j, .string); i = j; continue
            }
            if matches(tripleApos, at: i) {
                let j = stringEnd(from: i, open: tripleApos, close: tripleApos, escape: nil, multiline: true, limit: limit)
                emit(i, j, .string); i = j; continue
            }
            if c == QUOTE || c == APOS {
                let j = stringEnd(from: i, open: [c], close: [c], escape: c == QUOTE ? BACKSLASH : nil, multiline: false, limit: limit)
                let next = nextNonSpace(from: j, limit: limit)
                emit(i, j, expectKey && next < limit && (units[next] == EQ || units[next] == DOT) ? .attributeName : .string)
                i = j; continue
            }
            if c == EQ { expectKey = false; i += 1; continue }
            if c == LBRACE { bracketDepth += 1; expectKey = true; i += 1; continue }
            if c == COMMA && bracketDepth > 0 { expectKey = true; i += 1; continue }
            if c == LBRACKET { bracketDepth += 1; i += 1; continue }
            if c == RBRACKET || c == RBRACE { bracketDepth = max(0, bracketDepth - 1); i += 1; continue }
            if expectKey && (isLetter(c) || isDigit(c) || c == DASH) {
                var j = i
                while j < limit && (isLetter(units[j]) || isDigit(units[j]) || units[j] == DASH || units[j] == DOT) { j += 1 }
                emit(i, j, .attributeName); i = j; continue
            }
            if isDigit(c) || c == PLUS || c == DASH {
                var j = i + 1
                // Numbers and dates: digits, signs, separators.
                while j < limit, isDigit(units[j]) || isHexDigit(units[j]) || [DASH, COLON, DOT, PLUS, 95, 84, 90, 120, 111, 98].contains(units[j]) || units[j] == 32 && j + 1 < limit && isDigit(units[j + 1]) && word(from: i, to: j).count == 10 { j += 1 }
                emit(i, j, .number); i = j; continue
            }
            if isLetter(c) {
                let j = identifierEnd(from: i, limit: limit)
                let w = word(from: i, to: j)
                if ["true", "false", "inf", "nan"].contains(w) { emit(i, j, .constant) }
                i = j; continue
            }
            i += 1
        }
    }

    mutating func scanJSON() {
        var i = 0
        let limit = units.count
        let lineComment = Array("//".utf16), blockOpen = Array("/*".utf16), blockClose = Array("*/".utf16)
        while i < limit {
            let c = units[i]
            if c == QUOTE {
                let j = stringEnd(from: i, open: [QUOTE], close: [QUOTE], escape: BACKSLASH, multiline: false, limit: limit)
                let next = nextNonSpace(from: j, limit: limit)
                emit(i, j, next < limit && units[next] == COLON ? .attributeName : .string)
                i = j; continue
            }
            if c == DASH || isDigit(c) {
                let j = numberEnd(from: c == DASH ? i + 1 : i, limit: limit)
                emit(i, j, .number); i = j; continue
            }
            if matches(lineComment, at: i) { let j = endOfLine(from: i); emit(i, j, .comment); i = j; continue }
            if matches(blockOpen, at: i) { let j = find(blockClose, from: i + 2, limit: limit); emit(i, j, .comment); i = j; continue }
            if isLetter(c) {
                let j = identifierEnd(from: i, limit: limit)
                emit(i, j, .constant); i = j; continue
            }
            i += 1
        }
    }
}
