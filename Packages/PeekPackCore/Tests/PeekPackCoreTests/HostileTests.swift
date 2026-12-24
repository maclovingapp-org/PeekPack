import Foundation
import Testing
@testable import PeekPackCore

/// Quick Look runs PeekPack on whatever file is selected, so every reader has to survive files made
/// to break it: no crash, no hang, no runaway memory. These run on a thread with the small stack
/// that background work gets.
@Suite("Hostile files", .serialized)
struct HostileTests {
    /// Runs `work` on a 512 KB stack, as a Swift concurrency thread has, and returns how long it took.
    @discardableResult
    static func onSmallStack(_ work: @escaping @Sendable () -> Void) -> Duration {
        let start = ContinuousClock.now
        let done = DispatchSemaphore(value: 0)
        let thread = Thread { work(); done.signal() }
        thread.stackSize = 512 * 1024
        thread.start()
        done.wait()
        return ContinuousClock.now - start
    }

    static func parse(_ text: String, _ type: SpecimenType, _ name: String) -> Result<(DataNode, DataFormat), ParseFailure> {
        DataDocument.parse(text, type: type, fileName: name)
    }

    static func temporary(_ name: String, _ data: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PeekPackHostile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    @Test func deepJSON() {
        let time = Self.onSmallStack { _ = Self.parse(String(repeating: "[", count: 1_000_000), .json, "a.json") }
        #expect(time < .seconds(20))
        Self.onSmallStack { _ = Self.parse(String(repeating: "[", count: 150) + String(repeating: "]", count: 150), .json, "a.json") }
    }

    @Test func deepTOML() {
        Self.onSmallStack { _ = Self.parse("a = " + String(repeating: "[", count: 500_000), .toml, "a.toml") }
        Self.onSmallStack { _ = Self.parse("a = " + String(repeating: "{b=", count: 200_000), .toml, "a.toml") }
        Self.onSmallStack { _ = Self.parse(Array(repeating: "a", count: 200_000).joined(separator: ".") + " = 1", .toml, "a.toml") }
        Self.onSmallStack { _ = Self.parse("[" + Array(repeating: "a", count: 200_000).joined(separator: ".") + "]", .toml, "a.toml") }
    }

    @Test func manyQuotesInTOMLAreQuick() {
        let time = Self.onSmallStack { _ = Self.parse("a = \"\"\"x\"\"\"" + String(repeating: "\"", count: 300_000), .toml, "a.toml") }
        #expect(time < .seconds(20))
    }

    @Test func deepXML() {
        Self.onSmallStack { _ = Self.parse(String(repeating: "<a>", count: 200_000) + String(repeating: "</a>", count: 200_000), .xml, "a.xml") }
        Self.onSmallStack {
            let plist = "<plist>" + String(repeating: "<array>", count: 100_000) + String(repeating: "</array>", count: 100_000) + "</plist>"
            _ = Self.parse(plist, .propertyList, "a.plist")
        }
    }

    @Test func deepYAML() {
        let time = Self.onSmallStack {
            _ = Self.parse(String(repeating: "[", count: 100_000), .yaml, "a.yaml")
            _ = Self.parse(String(repeating: "- ", count: 50_000) + "x", .yaml, "a.yaml")
            _ = Self.parse(String(repeating: "[", count: 5_000) + String(repeating: "]", count: 5_000), .yaml, "a.yaml")
        }
        #expect(time < .seconds(20))
    }

    /// "Billion laughs": nine lines that stand for a billion values.
    static var laughs: String {
        var yaml = "a0: &a0 [x,x,x,x,x,x,x,x,x,x]\n"
        for level in 1...9 { yaml += "a\(level): &a\(level) [" + Array(repeating: "*a\(level - 1)", count: 10).joined(separator: ",") + "]\n" }
        return yaml
    }

    @Test func yamlAliasBomb() {
        let time = Self.onSmallStack {
            guard case let .failure(failure) = Self.parse(Self.laughs, .yaml, "a.yaml") else { Issue.record("a billion values were read"); return }
            #expect(failure.isLimit)
        }
        #expect(time < .seconds(20))
    }

    @Test func yamlAliasBombAsKeys() {
        let time = Self.onSmallStack { _ = Self.parse(Self.laughs + "? *a9\n: 1\n? *a8\n: 2\n", .yaml, "a.yaml") }
        #expect(time < .seconds(20))
    }

    @Test func aliasesStillExpand() throws {
        let tree = try YAMLReader.parse("base: &b {x: 1}\nother: *b\n? [p, q]\n: 3\n")
        #expect(tree.children[1].children.first?.value == "1")
        #expect(tree.children[2].value == "3")
    }

    @Test func binaryPlistThatSharesObjects() throws {
        // Each array holds the one before it ten times over; the file stores each only once.
        var object: NSArray = ["x"]
        for _ in 0..<9 { object = NSArray(array: Array(repeating: object, count: 10)) }
        nonisolated(unsafe) let nested = object
        let time = Self.onSmallStack {
            // Made by hand: PropertyListSerialization would write every copy.
            #expect(throws: ParseFailure.self) { try PlistReader.convertWithinLimits(nested) }
        }
        #expect(time < .seconds(20))
    }

    @Test func impossibleSubtitleTimes() {
        for time in ["1e300:00", "inf:00", "nan:00", "99999999999999999999:00:00", "-5:00"] {
            for cue in SubtitleReader.parse("1\n\(time) --> \(time)\nHi\n") {
                #expect(!SubtitleReader.format(cue.end).isEmpty)
            }
        }
        #expect(!SubtitleReader.format(1e300).isEmpty)
        #expect(SubtitleReader.parse("1\n00:01:02,500 --> 00:01:03,000\nHi\n").first?.start == 62.5)
    }

    @Test func subtitlesOfBlankLines() {
        let time = Self.onSmallStack { _ = SubtitleReader.parse(String(repeating: " \n", count: 1_000_000)) }
        #expect(time < .seconds(20))
    }

    @Test func windowsLineEndings() throws {
        let tree = try JSONReader.parseLines("{\"a\":1}\r\n{\"a\":2}\r\n{\"a\":3}\r\n")
        #expect(tree.children.count == 3)
    }

    @Test func tableWithAnEndlessRow() throws {
        // A quote that never closes makes the rest of the file one cell.
        let table = try CSVTable(data: Data(("a,b\n1,\"" + String(repeating: "x\n", count: 10_000_000)).utf8))
        table.indexMore(rows: 100)
        let start = ContinuousClock.now
        let bytes = table.row(0).reduce(0) { $0 + $1.utf8.count }
        #expect(bytes <= CSVTable.maxCellBytes * 2)
        #expect(ContinuousClock.now - start < .seconds(10))
    }

    @Test func tableWithAMillionColumns() throws {
        let table = try CSVTable(data: Data((String(repeating: "a,", count: 1_000_000) + "\n" + String(repeating: "1,", count: 1_000_000)).utf8))
        table.indexMore(rows: 10)
        #expect(table.header.count == CSVTable.maxColumns)
        #expect(table.row(0).count == CSVTable.maxColumns)
        #expect(table.columnCount == 1_000_001)
    }

    // MARK: Archives

    /// One tar header (ustar); `size` is written as is, so it can promise anything.
    static func tarHeader(_ name: String, sizeField: [UInt8], type: UInt8 = 48) -> Data {
        var block = [UInt8](repeating: 0, count: 512)
        for (k, b) in name.utf8.prefix(100).enumerated() { block[k] = b }
        for (k, b) in "0000644".utf8.enumerated() { block[100 + k] = b }
        for (k, b) in "00000000000".utf8.enumerated() { block[136 + k] = b }
        for (k, b) in sizeField.enumerated() { block[124 + k] = b }
        block[156] = type
        for (k, b) in "ustar\u{0}00".utf8.enumerated() { block[257 + k] = b }
        for k in 148..<156 { block[k] = 32 }
        let sum = block.reduce(0) { $0 + Int($1) }
        for (k, b) in String(format: "%06o", sum).utf8.enumerated() { block[148 + k] = b }
        block[154] = 0
        return Data(block)
    }

    static func octal(_ size: Int) -> [UInt8] { Array(String(format: "%011o", size).utf8) }

    @Test func sizesThatOverflow() {
        let entries = (0..<3).map { ArchiveEntry(path: "d/f\($0)", size: .max, modified: nil, isDirectory: false) }
        let listing = ArchiveListing(format: "Tar", compression: nil, entries: entries, isTruncated: false, problem: nil, encryptedHeaders: false, archiveBytes: 0)
        #expect(listing.totalSize == .max)
        #expect(ArchiveFolder.tree(from: entries).first?.size == .max)
    }

    @Test func pathsWithAThousandFolders() {
        Self.onSmallStack {
            let path = String(repeating: "a/", count: 300_000) + "file"
            let tree = ArchiveFolder.tree(from: [ArchiveEntry(path: path, size: 1, modified: nil, isDirectory: false)])
            #expect(tree.count == 1)
            #expect(tree[0].size == 1)
        }
    }

    @Test func longDotPathsAreQuick() throws {
        // A GNU long name ("././././…x") of 1 MB.
        let name = String(repeating: "./", count: 500_000) + "x"
        var tar = Self.tarHeader("././@LongLink", sizeField: Self.octal(name.utf8.count + 1), type: UInt8(ascii: "L"))
        var body = Data(name.utf8) + [0]
        body.append(Data(count: (512 - body.count % 512) % 512))
        tar += body + Self.tarHeader("short", sizeField: Self.octal(0)) + Data(count: 1024)
        let url = try Self.temporary("long.tar", tar)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let start = ContinuousClock.now
        let listing = ArchiveReader.list(url)
        #expect(ContinuousClock.now - start < .seconds(10))
        #expect(listing.entries.allSatisfy { $0.path.utf8.count <= ArchiveReader.maxPathBytes + 3 })
    }

    /// 62 GB of one letter in about 60 MB of gzip.
    @Test func compressionBombsStopInTime() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PeekPackBomb-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // One gzip member of 64 MB, repeated: gzip files may be joined end to end.
        let zeros = folder.appendingPathComponent("zeros")
        FileManager.default.createFile(atPath: zeros.path, contents: Data(repeating: 97, count: 64 << 20))
        let gzip = Process()
        gzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        gzip.arguments = ["-9", zeros.path]
        try gzip.run()
        gzip.waitUntilExit()
        let member = try Data(contentsOf: zeros.appendingPathExtension("gz"))
        var bomb = Data()
        for _ in 0..<1000 { bomb += member }
        let single = folder.appendingPathComponent("bomb.gz")
        try bomb.write(to: single)
        // The same behind a tar header that promises 60 GB (base-256 size).
        var size: [UInt8] = [0x80, 0, 0, 0]
        size += withUnsafeBytes(of: UInt64(60 << 30).bigEndian) { Array($0) }
        let header = folder.appendingPathComponent("header")
        try Self.tarHeader("zeros.bin", sizeField: size).write(to: header)
        let pack = Process()
        pack.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        pack.arguments = [header.path]
        try pack.run()
        pack.waitUntilExit()
        let tar = folder.appendingPathComponent("bomb.tar.gz")
        try (Data(contentsOf: header.appendingPathExtension("gz")) + bomb).write(to: tar)

        for url in [single, tar] {
            let start = ContinuousClock.now
            let listing = ArchiveReader.list(url)
            let time = ContinuousClock.now - start
            print("⏱ \(url.lastPathComponent): \(time), \(listing.entries.count) entries, \(listing.problem ?? "no problem")")
            #expect(time < .seconds(15))
            #expect(listing.entries.count == 1)
        }
    }

    @Test func textsThatStopInTheMiddle() {
        _ = Highlighter.tokens(for: "-", language: Language.named("json")!)
        for language in Language.all {
            for ending in ["-", "+", "0x", "1.", "1e", "1e-", "\"", "\\", "\"\\", "'", "`", "[", "[a](", "*", "**", "<", "</", "<a", "<!", "<a b=", "$", "${", "@", "#", "&", "a:", "!", "/", "/*", "|"] {
                for text in [ending, "a " + ending, "\n" + ending] {
                    for token in Highlighter.tokens(for: text, language: language) { #expect(token.location + token.length <= text.utf16.count) }
                }
            }
        }
    }

    /// The scanner reads 2 MB of any language while someone waits, so no pattern may take time that
    /// grows with the square of the file.
    @Test func colouringStaysLinear() {
        let patterns = ["[", "[a](", "`", "``", "*", "**a", "_", "<", "<a", "</", "<!--", "{", "}", "(", "\"", "'", "/*", "//", "#", "\\", "$(", "${", "a:", "- ", ": ", "&a ", "*a ",
                        "|", ">", "~", "!", "![", "@", "--", "a b ", "0x", "1e", "=", "a=", "<script>", "<style>", "\n", "\r\n", "\n#", "\n- [", "é", "\"\"\"", "'''", "<?", "<!", "%", ";"]
        // Processor time of this thread, so a busy Mac doesn't matter.
        func time(_ pattern: String, _ count: Int, _ language: Language) -> Duration {
            let units = Array(String(repeating: pattern, count: count).utf16)
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            _ = Highlighter.tokens(units: units, language: language)
            return .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
        }
        // One for each way of scanning, and the ones with the most rules of their own.
        let names = ["swift", "rust", "javascript", "python", "d", "html", "css", "diff", "ini", "markdown", "yaml", "toml", "json"]
        for language in names.compactMap({ Language.named($0) }) {
            for pattern in patterns {
                // Eight times the text takes about eight times as long, or sixty-four if it is squared.
                let long = time(pattern, 4_000, language)
                guard long > .milliseconds(50) else { continue }
                let ratios = (0..<3).map { _ in time(pattern, 4_000, language) / max(time(pattern, 500, language), .microseconds(1)) }
                #expect(ratios.min()! < 24, "\(language.id) with \(pattern.debugDescription): \(ratios)")
            }
        }
        let scripts = time("<script></script>", 60_000, Language.named("html")!)
        print("⏱ 60,000 scripts: \(scripts)")
        #expect(scripts < .seconds(5))
    }

    @Test func randomBytesNeverCrash() throws {
        var generator = SystemRandomNumberGenerator()
        let samples = ["{\"a\":[1,2,{\"b\":null}]}", "a: [1, *x]\nb: &x {c: d}\n", "[t]\na = [1, {b = \"c\"}]\n", "<a b=\"c\"><d>e</d></a>", "a,b\n\"1\n\",2\n",
                       "1\n00:00:01,000 --> 00:00:02,000\nHi\n"]
        for round in 0..<1500 {
            var bytes = Array(samples[round % samples.count].utf8)
            for _ in 0..<Int.random(in: 1...6, using: &generator) {
                let at = Int.random(in: 0..<bytes.count, using: &generator)
                switch Int.random(in: 0..<3, using: &generator) {
                case 0: bytes[at] = UInt8.random(in: 0...255, using: &generator)
                case 1: bytes.insert(contentsOf: bytes[at...].prefix(8), at: at)
                default: if bytes.count > 2 { bytes.remove(at: at) }
                }
            }
            let text = String(decoding: bytes, as: UTF8.self)
            for type in [SpecimenType.json, .yaml, .toml, .xml, .propertyList] { _ = Self.parse(text, type, "x") }
            _ = SubtitleReader.parse(text).map { SubtitleReader.format($0.end) }
            _ = LogReader.tokens(for: text)
            if let table = try? CSVTable(data: Data(bytes)) { table.indexMore(rows: 50); for row in 0..<table.rowCount { _ = table.row(row) } }
            _ = try? Notebook.parse(Data(bytes))
            for language in ["json", "yaml", "toml", "xml", "markdown", "python", "css"] {
                let length = text.utf16.count
                for token in Highlighter.tokens(for: text, language: Language.named(language)!) { #expect(token.location >= 0 && token.location + token.length <= length) }
            }
        }
    }
}
