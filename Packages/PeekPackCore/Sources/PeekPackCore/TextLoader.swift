import Foundation

/// The text encodings PeekPack recognises, in the order it tries them.
public enum TextEncoding: String, Sendable {
    case utf8 = "UTF-8"
    case utf8BOM = "UTF-8 with BOM"
    case utf16LE = "UTF-16 LE"
    case utf16BE = "UTF-16 BE"
    case utf32LE = "UTF-32 LE"
    case utf32BE = "UTF-32 BE"
    case windows1252 = "Windows Latin 1"
    case macRoman = "Mac Roman"

    public var foundation: String.Encoding {
        switch self {
        case .utf8, .utf8BOM: .utf8
        case .utf16LE: .utf16LittleEndian
        case .utf16BE: .utf16BigEndian
        case .utf32LE: .utf32LittleEndian
        case .utf32BE: .utf32BigEndian
        case .windows1252: .windowsCP1252
        case .macRoman: .macOSRoman
        }
    }
}

/// Text read from a file: possibly only its first part.
public struct LoadedText: Sendable {
    public var text: String
    public var encoding: TextEncoding
    /// Bytes of the file that were decoded.
    public var bytesRead: Int
    /// Size of the whole file.
    public var totalBytes: Int64
    public var isTruncated: Bool { Int64(bytesRead) < totalBytes }

    public init(text: String, encoding: TextEncoding, bytesRead: Int, totalBytes: Int64) {
        self.text = text
        self.encoding = encoding
        self.bytesRead = bytesRead
        self.totalBytes = totalBytes
    }
}

public enum PreviewError: Error, Equatable, Sendable {
    /// The file isn't text (it has NUL bytes or mostly control characters).
    case binary
    case unreadable(String)
    case empty
}

public enum TextLoader {
    /// Reads at most `limit` bytes of a file and decodes them.
    public static func load(_ url: URL, limit: Int) throws -> LoadedText {
        let (data, total) = try readPrefix(url, limit: limit)
        return try decode(data, totalBytes: total)
    }

    /// Reads the first `limit` bytes of a file without reading the rest.
    public static func readPrefix(_ url: URL, limit: Int) throws -> (Data, Int64) {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let total = Int64(try handle.seekToEnd())
            try handle.seek(toOffset: 0)
            let data = try handle.read(upToCount: limit) ?? Data()
            return (data, total)
        } catch {
            throw PreviewError.unreadable(error.localizedDescription)
        }
    }

    public static func decode(_ data: Data, totalBytes: Int64? = nil) throws -> LoadedText {
        let total = totalBytes ?? Int64(data.count)
        let truncated = Int64(data.count) < total
        if data.isEmpty { return LoadedText(text: "", encoding: .utf8, bytesRead: 0, totalBytes: total) }
        let bytes = [UInt8](data)
        let encoding = detectEncoding(bytes)
        guard let encoding else { throw PreviewError.binary }

        var body = bytes
        switch encoding {
        case .utf8BOM: body.removeFirst(3)
        case .utf16LE, .utf16BE:
            if body.count >= 2, (body[0] == 0xFF && body[1] == 0xFE) || (body[0] == 0xFE && body[1] == 0xFF) { body.removeFirst(2) }
            if body.count % 2 == 1 { body.removeLast() }
        case .utf32LE, .utf32BE:
            body.removeFirst(4)
            body.removeLast(body.count % 4)
        case .utf8:
            if truncated { body = trimIncompleteUTF8(body) }
        default: break
        }
        guard let text = String(bytes: body, encoding: encoding.foundation) ?? String(bytes: body, encoding: .isoLatin1) else {
            throw PreviewError.binary
        }
        return LoadedText(text: text, encoding: encoding, bytesRead: data.count, totalBytes: total)
    }

    /// Picks the encoding of a byte prefix, or nil if it doesn't look like text.
    public static func detectEncoding(_ bytes: [UInt8]) -> TextEncoding? {
        if bytes.count >= 3, bytes[0] == 0xEF, bytes[1] == 0xBB, bytes[2] == 0xBF { return .utf8BOM }
        if bytes.count >= 4, bytes[0] == 0xFF, bytes[1] == 0xFE, bytes[2] == 0, bytes[3] == 0 { return .utf32LE }
        if bytes.count >= 4, bytes[0] == 0, bytes[1] == 0, bytes[2] == 0xFE, bytes[3] == 0xFF { return .utf32BE }
        if bytes.count >= 2, bytes[0] == 0xFF, bytes[1] == 0xFE { return .utf16LE }
        if bytes.count >= 2, bytes[0] == 0xFE, bytes[1] == 0xFF { return .utf16BE }

        let sample = bytes.prefix(16_384)
        // UTF-16 without a BOM: zeros at every other position.
        if sample.count >= 8 {
            var evenZeros = 0, oddZeros = 0
            for (k, b) in sample.enumerated() where b == 0 { if k % 2 == 0 { evenZeros += 1 } else { oddZeros += 1 } }
            let half = sample.count / 2
            if oddZeros > half * 7 / 10 && evenZeros < half / 10 { return .utf16LE }
            if evenZeros > half * 7 / 10 && oddZeros < half / 10 { return .utf16BE }
        }
        var control = 0
        for b in sample {
            if b == 0 { return nil }
            if b < 32 && b != 9 && b != 10 && b != 13 && b != 12 && b != 27 && b != 8 { control += 1 }
        }
        if control * 20 > sample.count { return nil }
        if isValidUTF8(Array(sample), allowTruncatedEnd: true) { return .utf8 }
        return .windows1252
    }

    static func isValidUTF8(_ bytes: [UInt8], allowTruncatedEnd: Bool) -> Bool {
        var i = 0
        let n = bytes.count
        while i < n {
            let b = bytes[i]
            if b < 0x80 { i += 1; continue }
            let width: Int
            if b & 0xE0 == 0xC0 { width = 2; if b < 0xC2 { return false } }
            else if b & 0xF0 == 0xE0 { width = 3 }
            else if b & 0xF8 == 0xF0 { width = 4; if b > 0xF4 { return false } }
            else { return false }
            if i + width > n { return allowTruncatedEnd }
            for k in 1..<width where bytes[i + k] & 0xC0 != 0x80 { return false }
            i += width
        }
        return true
    }

    /// Drops a multi-byte character cut in half at the end of a prefix.
    static func trimIncompleteUTF8(_ bytes: [UInt8]) -> [UInt8] {
        var end = bytes.count
        var back = 0
        while back < 4, end - back - 1 >= 0 {
            let b = bytes[end - back - 1]
            if b & 0xC0 == 0x80 { back += 1; continue }
            if b >= 0xC0 {
                let width = b >= 0xF0 ? 4 : b >= 0xE0 ? 3 : 2
                if back + 1 < width { end = end - back - 1 }
            }
            break
        }
        return Array(bytes[0..<end])
    }

    /// A hex dump of the first bytes of a binary file, the fallback when it isn't text.
    public static func hexDump(_ data: Data, limit: Int = 4096) -> String {
        let bytes = [UInt8](data.prefix(limit))
        var lines: [String] = []
        lines.reserveCapacity(bytes.count / 16 + 1)
        var offset = 0
        while offset < bytes.count {
            let row = bytes[offset..<min(offset + 16, bytes.count)]
            var hex = ""
            for (k, b) in row.enumerated() {
                hex += String(format: "%02x", b)
                hex += k == 7 ? "  " : " "
            }
            hex = hex.padding(toLength: 50, withPad: " ", startingAt: 0)
            let ascii = String(row.map { $0 >= 32 && $0 < 127 ? Character(UnicodeScalar($0)) : "." })
            lines.append(String(format: "%08x  ", offset) + hex + " " + ascii)
            offset += 16
        }
        return lines.joined(separator: "\n")
    }
}

public enum ByteCount {
    public static func string(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

extension String {
    /// The first line without its line break, whichever kind that is ("\r\n" is one Character).
    public var firstLineOfText: Substring { prefix { !$0.isNewline } }
}
