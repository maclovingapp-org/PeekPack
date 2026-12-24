import Foundation
import Testing
@testable import PeekPackCore

/// The repository's Fixtures folder (made by script/make-fixtures.py).
let fixtures: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Fixtures")

func fixture(_ path: String) -> URL { fixtures.appendingPathComponent(path) }
func fixtureText(_ path: String) throws -> String { try TextLoader.load(fixture(path), limit: 4_000_000).text }

@Suite("Detection")
struct DetectionTests {
    @Test func coversSixtyLanguages() {
        #expect(Language.colouredLanguages.count >= 60)
        // Every language id is unique and every extension maps to one language.
        #expect(Set(Language.all.map(\.id)).count == Language.all.count)
    }

    @Test(arguments: [
        ("main.swift", SpecimenType.sourceCode), ("README.md", .markdown), ("package.json", .json),
        ("config.yml", .yaml), ("Cargo.toml", .toml), ("layout.xib", .xml), ("Info.plist", .propertyList),
        ("data.csv", .csv), ("data.tsv", .tsv), ("backup.tar.gz", .archive), ("movie.srt", .subtitles),
        ("system.log", .log), ("analysis.ipynb", .notebook), ("Dockerfile", .sourceCode), ("Makefile", .sourceCode),
    ])
    func typeForFileName(name: String, expected: SpecimenType) {
        #expect(Detection.type(forFileName: name) == expected)
    }

    @Test func unknownFilesAreNotClaimed() {
        #expect(Detection.type(forFileName: "photo.jpeg") == nil)
        #expect(Detection.type(forFileName: "movie.mov") == nil)
    }

    @Test func shebangPicksTheLanguage() {
        #expect(Detection.language(forFileName: "tool", firstLine: "#!/usr/bin/env python3").id == "python")
        #expect(Detection.language(forFileName: "tool", firstLine: "#!/bin/zsh").id == "shell")
        #expect(Detection.language(forFileName: "tool", firstLine: "hello").id == "plain")
    }

    @Test func everyFamilyHasTypes() {
        for family in PreviewFamily.allCases { #expect(!family.types.isEmpty) }
    }
}

@Suite("Text loading")
struct TextLoaderTests {
    @Test func detectsUTF16WithBOM() throws {
        let loaded = try TextLoader.load(fixture("edge/utf16.csv"), limit: 10_000)
        #expect(loaded.encoding == .utf16LE)
        #expect(loaded.text.hasPrefix("Face,Size"))
    }

    @Test func detectsWindowsLatin1() throws {
        let loaded = try TextLoader.load(fixture("tables/latin1.csv"), limit: 10_000)
        #expect(loaded.encoding == .windows1252)
        #expect(loaded.text.contains("Café"))
    }

    @Test func refusesBinary() {
        #expect(throws: PreviewError.binary) { try TextLoader.load(fixture("edge/not-really.json"), limit: 10_000) }
    }

    @Test func truncatesWithoutBreakingCharacters() throws {
        // "é" is two bytes; cut in the middle of it.
        let data = Data("abcé".utf8)
        let loaded = try TextLoader.decode(data.prefix(4), totalBytes: 5)
        #expect(loaded.text == "abc")
        #expect(loaded.isTruncated)
    }

    @Test func hexDumpShowsOffsets() {
        let dump = TextLoader.hexDump(Data([0, 1, 2, 65, 66]))
        #expect(dump.hasPrefix("00000000  00 01 02 41 42"))
        #expect(dump.hasSuffix("...AB"))
    }
}

@Suite("Highlighter")
struct HighlighterTests {
    func kinds(_ code: String, _ language: String) -> [(String, TokenKind)] {
        let tokens = Highlighter.tokens(for: code, language: Language.named(language)!)
        let ns = code as NSString
        return tokens.map { (ns.substring(with: $0.range), $0.kind) }
    }

    @Test func swiftBasics() {
        let result = kinds("let x = \"hi\" // note\nfunc go() -> Int { return 0x1F }", "swift")
        #expect(result.contains { $0 == ("let", .keyword) })
        #expect(result.contains { $0 == ("\"hi\"", .string) })
        #expect(result.contains { $0 == ("// note", .comment) })
        #expect(result.contains { $0 == ("go", .function) })
        #expect(result.contains { $0 == ("Int", .type) })
        #expect(result.contains { $0 == ("0x1F", .number) })
    }

    @Test func nestedSwiftComments() {
        let result = kinds("/* a /* b */ c */ let", "swift")
        #expect(result.first! == ("/* a /* b */ c */", .comment))
        #expect(result.last! == ("let", .keyword))
    }

    @Test func pythonTripleQuotes() {
        let result = kinds("def f():\n    \"\"\"Doc\n    more\"\"\"\n    return None", "python")
        #expect(result.contains { $0.0.hasPrefix("\"\"\"Doc") && $0.1 == .string })
        #expect(result.contains { $0 == ("None", .constant) })
    }

    @Test func htmlWithEmbeddedScript() {
        let result = kinds("<p class=\"a\">x &amp; y</p><script>let n = 1</script>", "html")
        #expect(result.contains { $0 == ("class", .attributeName) })
        #expect(result.contains { $0 == ("\"a\"", .string) })
        #expect(result.contains { $0 == ("&amp;", .constant) })
        #expect(result.contains { $0 == ("let", .keyword) })
    }

    @Test func cssProperties() {
        let result = kinds(".card { color: #fff; margin: 12px !important; }", "css")
        #expect(result.contains { $0 == (".card", .type) })
        #expect(result.contains { $0 == ("color", .attributeName) })
        #expect(result.contains { $0 == ("#fff", .number) })
        #expect(result.contains { $0 == ("12px", .number) })
    }

    @Test func jsonKeysAndValues() {
        let result = kinds("{\"a\": [1, true, \"b\"]}", "json")
        #expect(result.contains { $0 == ("\"a\"", .attributeName) })
        #expect(result.contains { $0 == ("\"b\"", .string) })
        #expect(result.contains { $0 == ("true", .constant) })
    }

    @Test func diffLines() {
        let result = kinds("--- a\n+++ b\n@@ -1 +1 @@\n-old\n+new\n same", "diff")
        #expect(result.contains { $0 == ("-old", .deleted) })
        #expect(result.contains { $0 == ("+new", .inserted) })
        #expect(result.contains { $0 == ("@@ -1 +1 @@", .meta) })
    }

    @Test func everyLanguageScansItsOwnFixtureOrASnippet() {
        let snippet = "# x\n// y\n/* z */ \"s\" 'c' 42 name(1) Type @attr $var"
        for language in Language.all {
            let tokens = Highlighter.tokens(for: snippet, language: language)
            // Ranges stay inside the text and don't overlap.
            var last = 0
            for token in tokens {
                #expect(token.location >= last, "\(language.id) overlaps")
                #expect(token.location + token.length <= (snippet as NSString).length, "\(language.id) runs past the end")
                last = token.location + token.length
            }
        }
    }

    @Test func unterminatedStringsStopAtTheEnd() {
        let tokens = Highlighter.tokens(for: "let s = \"never closed", language: Language.named("swift")!)
        #expect(tokens.last!.location + tokens.last!.length == 21)
    }

    @Test func oneMegabyteIsFast() throws {
        let large = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches/PeekPack-fixtures/big.swift")
        let text: String
        if FileManager.default.fileExists(atPath: large.path) {
            text = try String(contentsOf: large, encoding: .utf8)
        } else {
            text = String(repeating: try fixtureText("code/sample.swift"), count: 1_000_000 / 800)
        }
        var count = 0
        // Processor time, so other work on the Mac doesn't fail this.
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        count = Highlighter.tokens(for: text, language: Language.named("swift")!).count
        let elapsed = Duration.nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start)
        #expect(count > 10_000)
        // The debug build is slower than release; this guards against anything quadratic.
        #expect(elapsed < .seconds(2))
        print("Highlighted \(text.utf8.count) bytes into \(count) tokens in \(elapsed)")
    }
}

@Suite("Structured data")
struct DataTests {
    @Test func jsonKeepsOrder() throws {
        let root = try JSONReader.parse(try fixtureText("data/sample.json"))
        #expect(root.kind == .object)
        #expect(root.children.map(\.key) == ["name", "version", "private", "sheets", "paper", "accent", "ratio", "unicode"])
        #expect(root.children[3].children.count == 2)
        #expect(root.children[3].summary == "2 items")
        #expect(root.children.last?.value == "Café, naïve, 日本語")
    }

    @Test func brokenJSONSaysWhere() {
        do {
            _ = try JSONReader.parse(try fixtureText("data/broken.json"))
            Issue.record("Broken JSON parsed")
        } catch let failure as ParseFailure {
            #expect(failure.line == 4)
            #expect(failure.message.contains("“,” or “]”"))
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    @Test func jsonEscapesAndDepth() throws {
        let root = try JSONReader.parse(#"{"a":"x\nyé😀","b":[[]],"c":-1.5e3}"#)
        #expect(root.children[0].value == "x\nyé😀")
        #expect(root.children[2].value == "-1.5e3")
        let deep = String(repeating: "[", count: 600) + String(repeating: "]", count: 600)
        #expect(throws: ParseFailure.self) { try JSONReader.parse(deep) }
    }

    @Test func jsonWriterRoundTrips() throws {
        let original = try JSONReader.parse(try fixtureText("data/minified.json"))
        let formatted = JSONWriter.format(original)
        #expect(formatted.contains("\n  \"name\": \"PeekPack fixtures\""))
        let again = try JSONReader.parse(formatted)
        #expect(again.nodeCount == original.nodeCount)
    }

    @Test func jsonLines() throws {
        let result = DataDocument.parse(try fixtureText("data/events.jsonl"), type: .json, fileName: "events.jsonl")
        let (root, format) = try result.get()
        #expect(format == .jsonLines)
        #expect(root.children.count == 3)
    }

    @Test func yaml() throws {
        let root = try YAMLReader.parse(try fixtureText("data/sample.yaml"))
        #expect(root.children.map(\.key) == ["press", "sheets", "notes", "released", "ratio", "empty"])
        #expect(root.children[0].children.first { $0.key == "duplex" }?.kind == .bool)
        #expect(root.children[5].kind == .null)
        #expect(root.children[4].kind == .number)
    }

    @Test func brokenYAML() {
        #expect(throws: ParseFailure.self) { try YAMLReader.parse(try fixtureText("data/broken.yaml")) }
    }

    @Test func toml() throws {
        let root = try TOMLReader.parse(try fixtureText("data/sample.toml"))
        #expect(root.children.map(\.key) == ["title", "version", "ratio", "enabled", "started", "paper", "faces"])
        let paper = root.children[5]
        #expect(paper.children.map(\.key) == ["stock", "gsm", "sizes", "margins"])
        let faces = root.children[6]
        #expect(faces.kind == .array && faces.children.count == 2)
        #expect(faces.children[1].children.last?.key == "inline")
        #expect(root.children[4].kind == .date)
    }

    @Test func tomlErrors() {
        #expect(throws: ParseFailure.self) { try TOMLReader.parse("a = 1\na = 2") }
        #expect(throws: ParseFailure.self) { try TOMLReader.parse("name = unquoted words") }
        #expect(throws: ParseFailure.self) { try TOMLReader.parse("[t]\n[t]") }
    }

    @Test func xml() throws {
        let root = try XMLTreeReader.parse(try Data(contentsOf: fixture("data/sample.xml")))
        #expect(root.key == "catalogue")
        let face = root.children.first { $0.key == "face" }!
        #expect(face.children.first?.key == "@category")
        #expect(face.children.contains { $0.key == "sample" && $0.value == "Sphinx of black quartz & judge" })
    }

    @Test func brokenXML() {
        do {
            _ = try XMLTreeReader.parse(try Data(contentsOf: fixture("data/broken.xml")))
            Issue.record("Broken XML parsed")
        } catch let failure as ParseFailure {
            #expect(failure.line != nil)
        } catch {
            Issue.record("Unexpected error \(error)")
        }
    }

    @Test func xmlPlistKeepsOrder() throws {
        let root = try PlistReader.parse(try Data(contentsOf: fixture("data/sample.plist")))
        #expect(root.children.map(\.key) == ["CFBundleName", "CFBundleVersion", "LSMinimumSystemVersion", "Weights", "Variable", "Ratio", "Icon"])
        #expect(root.children[6].kind == .data)
    }

    @Test func binaryPlist() throws {
        let data = try Data(contentsOf: fixture("data/binary.plist"))
        let root = try PlistReader.parse(data)
        #expect(root.children.count == 7)
        #expect(PlistReader.xmlText(fromBinary: data)?.contains("<key>CFBundleName</key>") == true)
    }
}

@Suite("Tables")
struct TableTests {
    @Test func csvWithQuotes() throws {
        let table = try CSVTable(url: fixture("tables/sample.csv"))
        table.indexMore(rows: 1000)
        #expect(table.delimiterName == "Comma")
        #expect(table.header == ["Face", "Category", "Weights", "Released", "Licence", "Notes"])
        #expect(table.rowCount == 5)
        #expect(table.row(0)[2] == "400, 500, 700")
        #expect(table.row(3)[5] == "An \"old\" face")
        #expect(table.row(4).count == 6)
        #expect(table.isComplete)
    }

    @Test func semicolonAndTab() throws {
        let semi = try CSVTable(url: fixture("tables/semicolon.csv"))
        #expect(semi.delimiterName == "Semicolon")
        #expect(semi.header.count == 4)
        let tsv = try CSVTable(url: fixture("tables/sample.tsv"), delimiterHint: 9)
        tsv.indexMore(rows: 10)
        #expect(tsv.delimiterName == "Tab")
        #expect(tsv.row(1)[2] == "Black, red")
    }

    @Test func encodings() throws {
        let latin = try CSVTable(url: fixture("tables/latin1.csv"))
        latin.indexMore(rows: 10)
        #expect(latin.encoding == .windows1252)
        #expect(latin.row(0)[0] == "Café du Commerce")
        let wide = try CSVTable(url: fixture("edge/utf16.csv"))
        wide.indexMore(rows: 10)
        #expect(wide.header == ["Face", "Size"])
        #expect(wide.row(1) == ["Red Hat Mono", "11"])
    }

    @Test func quotedLineBreaks() throws {
        let table = try CSVTable(data: Data("a,b\n\"one\ntwo\",3\nx,y\n".utf8))
        table.indexMore(rows: 10)
        #expect(table.rowCount == 2)
        #expect(table.row(0) == ["one\ntwo", "3"])
    }

    @Test func fiftyMegabytesShowFirstRowsQuickly() throws {
        let url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches/PeekPack-fixtures/big.csv")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let clock = ContinuousClock()
        var first: [String] = []
        let elapsed = try clock.measure {
            let table = try CSVTable(url: url)
            table.indexMore(rows: 2000)
            first = table.row(0)
        }
        #expect(first.count == 8)
        #expect(elapsed < .milliseconds(300))
        print("First rows of a 50 MB CSV in \(elapsed)")
    }
}

@Suite("Archives")
struct ArchiveTests {
    @Test(arguments: ["sample.zip", "sample.tar", "sample.tar.gz", "sample.tar.bz2", "sample.tar.xz", "sample.7z"])
    func listsEveryFormat(name: String) {
        let listing = ArchiveReader.list(fixture("archives/" + name))
        #expect(listing.problem == nil)
        #expect(listing.fileCount == 5, "\(name): \(listing.entries.map(\.path))")
        #expect(listing.entries.contains { $0.path == "Specimen/sheets/north.txt" && $0.size == 2400 })
    }

    @Test func rar() {
        let listing = ArchiveReader.list(fixture("archives/sample.rar"))
        #expect(listing.format.hasPrefix("RAR"))
        #expect(listing.fileCount == 2)
    }

    @Test func compressionIsNamed() {
        #expect(ArchiveReader.list(fixture("archives/sample.tar.gz")).compression == "gzip")
        #expect(ArchiveReader.list(fixture("archives/sample.tar.xz")).compression == "xz")
        #expect(ArchiveReader.list(fixture("archives/sample.zip")).format == "ZIP")
    }

    @Test func encryptedZipListsNamesAndSaysSo() {
        let listing = ArchiveReader.list(fixture("archives/encrypted.zip"))
        #expect(listing.isEncrypted)
        #expect(listing.fileCount == 5)
    }

    @Test func damagedZipKeepsWhatItRead() {
        let listing = ArchiveReader.list(fixture("archives/damaged.zip"))
        #expect(listing.problem != nil || listing.entries.count < 8)
    }

    @Test func singleCompressedFile() {
        let listing = ArchiveReader.list(fixture("archives/notes.txt.gz"))
        #expect(listing.format == "Compressed file")
        #expect(listing.entries.first?.path == "notes.txt")
        #expect(listing.entries.first?.size == 9500)
    }

    @Test func notAnArchive() {
        let listing = ArchiveReader.list(fixture("code/sample.swift"))
        #expect(listing.entries.isEmpty)
        #expect(listing.problem != nil)
    }

    @Test func treeAddsMissingFolders() {
        let tree = ArchiveFolder.tree(from: [
            ArchiveEntry(path: "a/b/c.txt", size: 10, modified: nil, isDirectory: false),
            ArchiveEntry(path: "a/d.txt", size: 5, modified: nil, isDirectory: false),
            ArchiveEntry(path: "__MACOSX/a/._d.txt", size: 1, modified: nil, isDirectory: false),
        ])
        #expect(tree.count == 1)
        #expect(tree[0].name == "a")
        #expect(tree[0].size == 15)
        #expect(tree[0].children.first?.name == "b")
    }
}

@Suite("Text formats")
struct TextFormatTests {
    @Test func srt() throws {
        let cues = SubtitleReader.parse(try fixtureText("text/sample.srt"))
        #expect(cues.count == 3)
        #expect(cues[1].text == "And actually see the file.")
        #expect(cues[2].start == 7)
        #expect(SubtitleReader.format(cues[0].end) == "00:03.500")
    }

    @Test func vtt() throws {
        let cues = SubtitleReader.parse(try fixtureText("text/sample.vtt"))
        #expect(cues.count == 2)
        #expect(cues[0].end == 3.5)
        #expect(cues[1].text == "And actually see the file.")
    }

    @Test func logLevels() {
        #expect(LogReader.marks(for: "2026-11-13 09:30:04.761 ERROR press[412]: failed").level == .error)
        #expect(LogReader.marks(for: "2026-11-13 09:30:04.761 ERROR press").timestamp == NSRange(location: 0, length: 23))
        #expect(LogReader.marks(for: "Nov 13 09:31:10 host kernel[0]: notice: fan").level == .notice)
        #expect(LogReader.marks(for: "[2026-11-13T09:32:00Z] FATAL stopped").level == .fault)
        #expect(LogReader.marks(for: "no level in ERRORS_COUNT here").level == nil)
    }

    @Test func notebook() throws {
        let book = try Notebook.parse(try Data(contentsOf: fixture("text/ink.ipynb")))
        #expect(book.language == "python")
        #expect(book.cells.count == 5)
        #expect(book.cells[0].kind == .markdown)
        #expect(book.cells[1].outputs == [.stream(name: "stdout", text: "North 0.42\nSouth 0.17\n")])
        if case .image(let data, let format) = book.cells[3].outputs.first {
            #expect(format == "png")
            #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        } else {
            Issue.record("No image output")
        }
        if case .error(let name, _, let traceback) = book.cells[4].outputs.first {
            #expect(name == "KeyError")
            #expect(!traceback.contains("\u{1B}"))
        } else {
            Issue.record("No error output")
        }
    }
}

@Suite("Settings")
struct SettingsTests {
    @Test func roundTrip() {
        let suite = "peekpack.tests.\(UUID().uuidString)"
        let store = SettingsStore(suiteName: suite)
        #expect(store.loadResult() == .defaults)
        var settings = PeekSettings()
        settings.theme = .blueprint
        settings.fontSize = 15
        settings.disabledTypes = [.csv, .archive]
        #expect(store.save(settings))
        #expect(store.load() == settings)
        UserDefaults().removePersistentDomain(forName: suite)
    }

    @Test func newerVersionIsNotOverwritten() throws {
        let suite = "peekpack.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(Data(#"{"version": 99, "theme": "ink", "disabledTypes": ["csv", "holograms"]}"#.utf8), forKey: SettingsStore.key)
        let store = SettingsStore(suiteName: suite)
        guard case let .newer(settings) = store.loadResult() else { Issue.record("Not read as newer"); return }
        #expect(settings.theme == .ink)
        #expect(settings.disabledTypes == [.csv])
        #expect(!store.save(PeekSettings()))
        UserDefaults().removePersistentDomain(forName: suite)
    }

    @Test func damagedSettingsAreSetAside() {
        let suite = "peekpack.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(Data("not json".utf8), forKey: SettingsStore.key)
        let store = SettingsStore(suiteName: suite)
        #expect(store.loadResult() == .damaged)
        #expect(defaults.data(forKey: SettingsStore.key + ".damaged") != nil)
        #expect(store.load() == PeekSettings())
        UserDefaults().removePersistentDomain(forName: suite)
    }

    @Test func fontSizeIsClamped() throws {
        let settings = try JSONDecoder().decode(PeekSettings.self, from: Data(#"{"fontSize": 400}"#.utf8))
        #expect(settings.fontSize == 24)
    }
}
