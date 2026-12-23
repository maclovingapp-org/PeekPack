import Foundation

public enum LogLevel: String, Sendable, CaseIterable {
    case fault, error, warning, notice, info, debug
}

/// Marks timestamps and levels in log lines so they can be set apart from the message.
public enum LogReader {
    public struct LineMarks: Sendable, Equatable {
        public var timestamp: NSRange?
        public var level: LogLevel?
        public var levelRange: NSRange?
    }

    private static let levelWords: [(String, LogLevel)] = [
        ("FATAL", .fault), ("CRITICAL", .fault), ("CRIT", .fault), ("EMERG", .fault), ("ALERT", .fault), ("PANIC", .fault), ("FAULT", .fault),
        ("ERROR", .error), ("ERR", .error), ("SEVERE", .error), ("FAIL", .error), ("FAILED", .error),
        ("WARNING", .warning), ("WARN", .warning),
        ("NOTICE", .notice),
        ("INFO", .info), ("INFORMATION", .info),
        ("DEBUG", .debug), ("TRACE", .debug), ("VERBOSE", .debug), ("DBG", .debug),
    ]

    /// Marks for each line of `text`, with ranges in UTF-16 offsets of the whole text.
    public static func tokens(for text: String) -> [Token] {
        var tokens: [Token] = []
        let ns = text as NSString
        var lineStart = 0
        let length = ns.length
        while lineStart < length {
            var lineEnd = 0, contentsEnd = 0
            ns.getLineStart(nil, end: &lineEnd, contentsEnd: &contentsEnd, for: NSRange(location: lineStart, length: 0))
            let marks = self.marks(for: ns.substring(with: NSRange(location: lineStart, length: min(contentsEnd - lineStart, 240))))
            if let ts = marks.timestamp { tokens.append(Token(location: lineStart + ts.location, length: ts.length, kind: .comment)) }
            if let level = marks.level, let range = marks.levelRange {
                let kind: TokenKind = switch level {
                case .fault, .error: .deleted
                case .warning: .attribute
                case .notice, .info: .keyword
                case .debug: .comment
                }
                tokens.append(Token(location: lineStart + range.location, length: range.length, kind: kind))
            }
            if lineEnd <= lineStart { break }
            lineStart = lineEnd
        }
        return tokens
    }

    public static func marks(for line: String) -> LineMarks {
        var marks = LineMarks()
        let units = Array(line.utf16)
        // Timestamp at the start: digits and separators, or a syslog month name.
        var i = 0
        if let first = units.first, (first == 91 || first == 40) { i = 1 } // [ or (
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let prefix3 = String(line.dropFirst(i).prefix(3))
        var j = i
        if months.contains(prefix3) {
            j = i + 3
            while j < units.count && (units[j] == 32 || (units[j] >= 48 && units[j] <= 58) || units[j] == 46) { j += 1 }
        } else if i < units.count && units[i] >= 48 && units[i] <= 57 {
            while j < units.count {
                let c = units[j]
                if (c >= 48 && c <= 58) || c == 45 || c == 46 || c == 47 || c == 44 || c == 84 || c == 90 || c == 43 { j += 1; continue }
                if c == 32, j + 1 < units.count, units[j + 1] >= 48 && units[j + 1] <= 57, j - i <= 11 { j += 1; continue }
                break
            }
            if j - i < 6 { j = i }
        }
        if j > i {
            if j < units.count && (units[j] == 93 || units[j] == 41) { j += 1 }
            var end = j
            while end > 0 && units[end - 1] == 32 { end -= 1 }
            marks.timestamp = NSRange(location: 0, length: end)
        }
        // Level word: an upper or title case word within the first 120 characters.
        var k = j
        let limit = min(units.count, 120)
        while k < limit {
            let c = units[k]
            let isLetter = (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
            if !isLetter { k += 1; continue }
            var e = k
            while e < limit && ((units[e] >= 65 && units[e] <= 90) || (units[e] >= 97 && units[e] <= 122)) { e += 1 }
            let before = k > 0 ? units[k - 1] : 32
            let after = e < units.count ? units[e] : 32
            let separated = !(before >= 48 && before <= 57) && before != 95 && after != 95 && !((after >= 48 && after <= 57))
            if separated {
                let word = String(utf16CodeUnits: Array(units[k..<e]), count: e - k)
                let upper = word.uppercased()
                // Upper or title case, or a lower-case word followed by a colon ("notice:").
                let colonAfter = after == 58
                if word == upper || word.prefix(1) == word.prefix(1).uppercased() && word.count <= 8 || colonAfter {
                    if let match = levelWords.first(where: { $0.0 == upper }) {
                        // Single letters such as "E" or "W" in Android logs are too risky; words only.
                        marks.level = match.1
                        marks.levelRange = NSRange(location: k, length: e - k)
                        return marks
                    }
                }
            }
            k = e
        }
        return marks
    }
}
