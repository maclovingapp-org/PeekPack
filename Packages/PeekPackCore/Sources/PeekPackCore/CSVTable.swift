import Foundation

/// A delimited table read without loading it into memory: the file is mapped, rows are indexed
/// by byte offset as far as needed, and a row's cells are decoded only when it is shown.
public final class CSVTable: @unchecked Sendable {
    public let delimiter: UInt8
    public let encoding: TextEncoding
    public let totalBytes: Int64
    public private(set) var header: [String] = []
    public private(set) var columnCount = 0

    private let bytes: Data
    /// The part of `bytes` that is read (it skips a BOM and stops at the size limit).
    private let byteEnd: Int
    /// The file goes on after `byteEnd`.
    private let stopsEarly: Bool
    private let lock = NSLock()
    /// Byte offset where each data row starts; the last element is the end of the indexed part.
    private var offsets: [Int] = []
    private var indexedTo = 0
    private var complete = false
    private let decodeEncoding: String.Encoding
    private var cache: [Int: [String]] = [:]

    public static let maxRows = 1_000_000
    /// Columns shown; a wider table says so.
    public static let maxColumns = 1000
    /// Text decoded for one cell, and for one row. A quote that is never closed makes the rest of
    /// the file a single cell.
    static let maxCellBytes = 64 * 1024
    static let maxRowBytes = 4 << 20
    private var cachedBytes = 0

    /// Maps a file. `limit` bounds how much of a huge file is ever indexed.
    public convenience init(url: URL, delimiterHint: UInt8? = nil, limit: Int = 512 * 1024 * 1024) throws {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: [.alwaysMapped])
        } catch {
            throw PreviewError.unreadable(error.localizedDescription)
        }
        try self.init(data: data, delimiterHint: delimiterHint, limit: limit)
    }

    public init(data source: Data, delimiterHint: UInt8? = nil, limit: Int = 512 * 1024 * 1024) throws {
        totalBytes = Int64(source.count)
        let head = [UInt8](source.prefix(65_536))
        guard let detected = TextLoader.detectEncoding(head) else { throw PreviewError.binary }
        encoding = detected
        // The source is used in place (it is usually memory-mapped); only wide encodings are copied.
        var firstByte = 0
        switch detected {
        case .utf8BOM:
            firstByte = 3
            decodeEncoding = .utf8
            bytes = source
            byteEnd = min(source.count, limit)
            stopsEarly = source.count > limit
        case .utf16LE, .utf16BE, .utf32LE, .utf32BE:
            // Wide encodings are converted to UTF-8 up front (only the first 64 MB).
            let text = (try? TextLoader.decode(Data(source.prefix(64 * 1024 * 1024)), totalBytes: Int64(source.count)).text) ?? ""
            bytes = Data(text.utf8)
            byteEnd = bytes.count
            stopsEarly = source.count > 64 * 1024 * 1024
            decodeEncoding = .utf8
        case .windows1252, .macRoman:
            decodeEncoding = detected.foundation
            bytes = source
            byteEnd = min(source.count, limit)
            stopsEarly = source.count > limit
        case .utf8:
            decodeEncoding = .utf8
            bytes = source
            byteEnd = min(source.count, limit)
            stopsEarly = source.count > limit
        }
        let data = bytes
        delimiter = Self.detectDelimiter(data, preferred: delimiterHint)
        // Header row.
        let headerEnd = rowEnd(from: firstByte)
        let names = scan(from: firstByte, to: min(headerEnd, firstByte + Self.maxRowBytes))
        header = names.cells
        columnCount = names.count
        indexedTo = nextRowStart(after: headerEnd)
        offsets = [indexedTo]
        if indexedTo >= byteEnd { complete = true }
    }

    // MARK: Index

    public var rowCount: Int {
        lock.lock(); defer { lock.unlock() }
        return offsets.count - 1
    }

    public var isComplete: Bool {
        lock.lock(); defer { lock.unlock() }
        return complete
    }

    /// Whether the index stopped early because the file is larger than PeekPack reads.
    public var isTruncated: Bool { stopsEarly || (isComplete && rowCount >= Self.maxRows) }

    /// Indexes up to `count` more rows. Returns true when the whole file is indexed.
    @discardableResult
    public func indexMore(rows count: Int) -> Bool {
        lock.lock()
        var position = indexedTo
        let done = complete
        lock.unlock()
        if done { return true }
        var newOffsets: [Int] = []
        newOffsets.reserveCapacity(count)
        var finished = false
        for _ in 0..<count {
            let end = rowEnd(from: position)
            let next = nextRowStart(after: end)
            if end > position || next < byteEnd { newOffsets.append(next) }
            position = next
            if position >= byteEnd { finished = true; break }
        }
        lock.lock()
        offsets.append(contentsOf: newOffsets)
        indexedTo = position
        if finished || offsets.count - 1 >= Self.maxRows { complete = true }
        let result = complete
        lock.unlock()
        return result
    }

    /// Cells of data row `index` (0 is the first row after the header).
    public func row(_ index: Int) -> [String] {
        lock.lock()
        if let cached = cache[index] { lock.unlock(); return cached }
        guard index >= 0, index + 1 < offsets.count else { lock.unlock(); return [] }
        let start = offsets[index]
        let next = offsets[index + 1]
        lock.unlock()
        var end = next
        // Trim the line break.
        bytes.withUnsafeBytes { raw in
            let p = raw.bindMemory(to: UInt8.self)
            while end > start, p[end - 1] == 10 || p[end - 1] == 13 { end -= 1 }
        }
        let result = cells(from: start, to: end)
        lock.lock()
        if cache.count > 4096 || cachedBytes > 32 << 20 {
            cache.removeAll(keepingCapacity: true)
            cachedBytes = 0
        }
        cache[index] = result
        cachedBytes += min(end - start, Self.maxRowBytes)
        lock.unlock()
        return result
    }

    // MARK: Scanning

    /// The end of the row starting at `start` (the index of its line break, or the end of the data).
    func rowEnd(from start: Int) -> Int {
        var i = start
        var quoted = false
        let n = byteEnd
        return bytes.withUnsafeBytes { raw -> Int in
            let p = raw.bindMemory(to: UInt8.self)
            while i < n {
                let c = p[i]
                if c == 34 {
                    if quoted, i + 1 < n, p[i + 1] == 34 { i += 2; continue }
                    quoted.toggle()
                } else if !quoted && (c == 10 || c == 13) {
                    return i
                }
                i += 1
            }
            return n
        }
    }

    func nextRowStart(after end: Int) -> Int {
        var i = end
        bytes.withUnsafeBytes { raw in
            let p = raw.bindMemory(to: UInt8.self)
            if i < byteEnd && p[i] == 13 { i += 1 }
            if i < byteEnd && p[i] == 10 { i += 1 }
        }
        return i
    }

    /// The cells of a row, at most `maxColumns` of them.
    func cells(from start: Int, to end: Int) -> [String] { scan(from: start, to: min(end, start + Self.maxRowBytes)).cells }

    /// The cells PeekPack shows, and how many there are.
    private func scan(from start: Int, to end: Int) -> (cells: [String], count: Int) {
        var result: [String] = []
        var count = 1
        var field = [UInt8]()
        var i = start
        var quoted = false
        var wasQuoted = false
        bytes.withUnsafeBytes { raw in
            let p = raw.bindMemory(to: UInt8.self)
            func append(_ c: UInt8) { if field.count < Self.maxCellBytes { field.append(c) } }
            while i < end {
                let c = p[i]
                if quoted {
                    if c == 34 {
                        if i + 1 < end && p[i + 1] == 34 { append(34); i += 2; continue }
                        quoted = false
                    } else {
                        append(c)
                    }
                } else if c == 34 && field.isEmpty && !wasQuoted {
                    quoted = true
                    wasQuoted = true
                } else if c == delimiter {
                    if result.count < Self.maxColumns { result.append(decode(field)) }
                    count += 1
                    field.removeAll(keepingCapacity: true)
                    wasQuoted = false
                } else if c != 13 {
                    append(c)
                }
                i += 1
            }
        }
        if result.count < Self.maxColumns { result.append(decode(field)) }
        return (result, count)
    }

    func decode(_ field: [UInt8]) -> String {
        if decodeEncoding == .utf8 { return String(decoding: field, as: UTF8.self) }
        return String(bytes: field, encoding: decodeEncoding) ?? String(decoding: field, as: UTF8.self)
    }

    /// Picks the delimiter that splits the first lines into the most consistent number of columns.
    static func detectDelimiter(_ data: Data, preferred: UInt8?) -> UInt8 {
        let candidates: [UInt8] = [44, 9, 59, 124] // , tab ; |
        let sample = [UInt8](data.prefix(32_768))
        var lines: [[UInt8]] = []
        var current: [UInt8] = []
        var quoted = false
        for c in sample {
            if c == 34 { quoted.toggle() }
            if !quoted && c == 10 {
                lines.append(current)
                current.removeAll()
                if lines.count >= 40 { break }
            } else {
                current.append(c)
            }
        }
        if !current.isEmpty && lines.count < 40 { lines.append(current) }
        if lines.count > 1 && sample.count == 32_768 { lines.removeLast() }

        var best: (UInt8, Double) = (preferred ?? 44, -1)
        for candidate in candidates {
            let counts = lines.map { line -> Int in
                var n = 0
                var q = false
                for c in line {
                    if c == 34 { q.toggle() } else if c == candidate && !q { n += 1 }
                }
                return n
            }
            guard let first = counts.first, first > 0 else { continue }
            let consistent = counts.filter { $0 == first }.count
            var score = Double(consistent) / Double(counts.count) * 100 + Double(min(first, 50))
            if candidate == preferred { score += 25 }
            if score > best.1 { best = (candidate, score) }
        }
        return best.0
    }

    public var delimiterName: String {
        switch delimiter {
        case 44: "Comma"
        case 9: "Tab"
        case 59: "Semicolon"
        case 124: "Pipe"
        default: "Delimiter"
        }
    }
}
