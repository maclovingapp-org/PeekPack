import Foundation

public struct SubtitleCue: Sendable, Equatable {
    public var index: Int
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String

    public init(index: Int, start: TimeInterval, end: TimeInterval, text: String) {
        self.index = index
        self.start = start
        self.end = end
        self.text = text
    }
}

/// SubRip (.srt), WebVTT (.vtt) and YouTube (.sbv) subtitles as a list of cues.
public enum SubtitleReader {
    public static func parse(_ text: String) -> [SubtitleCue] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var cues: [SubtitleCue] = []
        for block in normalized.components(separatedBy: "\n\n") {
            var lines = block.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            lines = Array(lines.drop { $0.trimmingCharacters(in: .whitespaces).isEmpty })
            guard !lines.isEmpty else { continue }
            if lines[0].hasPrefix("WEBVTT") || lines[0].hasPrefix("NOTE") || lines[0].hasPrefix("STYLE") || lines[0].hasPrefix("REGION") { continue }
            guard let timingIndex = lines.prefix(2).firstIndex(where: { $0.contains("-->") || isSBVTiming($0) }) else { continue }
            guard let (start, end) = parseTiming(lines[timingIndex]) else { continue }
            let body = lines[(timingIndex + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            cues.append(SubtitleCue(index: cues.count + 1, start: start, end: end, text: stripTags(body)))
        }
        return cues
    }

    static func isSBVTiming(_ line: String) -> Bool {
        let parts = line.split(separator: ",")
        return parts.count == 2 && parts.allSatisfy { parseTime(String($0)) != nil }
    }

    static func parseTiming(_ line: String) -> (TimeInterval, TimeInterval)? {
        let parts: [String]
        if line.contains("-->") {
            parts = line.components(separatedBy: "-->").map { $0.trimmingCharacters(in: .whitespaces) }
        } else {
            parts = line.split(separator: ",").map(String.init)
        }
        guard parts.count == 2 else { return nil }
        // WebVTT puts cue settings after the end time.
        let endText = parts[1].split(separator: " ").first.map(String.init) ?? parts[1]
        guard let start = parseTime(parts[0]), let end = parseTime(endText) else { return nil }
        return (start, end)
    }

    /// 00:01:02,500 or 01:02.500 or 0:01:02.500.
    static func parseTime(_ text: String) -> TimeInterval? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let pieces = cleaned.split(separator: ":")
        guard (2...3).contains(pieces.count) else { return nil }
        var total: TimeInterval = 0
        for piece in pieces {
            guard let value = Double(piece), value >= 0 else { return nil }
            total = total * 60 + value
        }
        // Nothing runs for a year; "1e300" is a number too.
        return total < 31_536_000 ? total : nil
    }

    static func stripTags(_ text: String) -> String {
        guard text.contains("<") || text.contains("{") else { return text }
        var out = ""
        var inTag = false
        var inBrace = false
        for c in text {
            if c == "<" { inTag = true; continue }
            if c == ">" && inTag { inTag = false; continue }
            if c == "{" && !inTag { inBrace = true; continue }
            if c == "}" && inBrace { inBrace = false; continue }
            if !inTag && !inBrace { out.append(c) }
        }
        return out
    }

    /// 1:02:03.500 or 02:03.500, as shown in the preview.
    public static func format(_ time: TimeInterval) -> String {
        let millis = Int((min(max(time, 0), 1e12) * 1000).rounded())
        let h = millis / 3_600_000, m = (millis / 60_000) % 60, s = (millis / 1000) % 60, ms = millis % 1000
        return h > 0 ? String(format: "%d:%02d:%02d.%03d", h, m, s, ms) : String(format: "%02d:%02d.%03d", m, s, ms)
    }
}
