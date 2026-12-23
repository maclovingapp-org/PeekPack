import AppKit
import XCTest
@testable import PeekPackKit

/// A local copy of the repository's Fixtures folder. script/test.sh copies it to the local disk
/// first: this repository can be on a network volume, and reading one from the test runner asks for
/// a privacy permission, which would stop the run.
let fixtures = ProcessInfo.processInfo.environment["PEEKPACK_FIXTURES"].map { URL(fileURLWithPath: $0) }
    ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches/PeekPack-fixtures/small")
let largeFixtures = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Caches/PeekPack-fixtures")

func fixtureFiles() -> [URL] {
    let enumerator = FileManager.default.enumerator(at: fixtures, includingPropertiesForKeys: nil)!
    return enumerator.compactMap { $0 as? URL }.filter { !$0.hasDirectoryPath && !$0.path.contains("/Large/") && $0.lastPathComponent != ".DS_Store" }
        .sorted { $0.path < $1.path }
}

final class PreviewLoaderTests: XCTestCase {
    func testEveryFixtureGivesAPreview() {
        let files = fixtureFiles()
        XCTAssertGreaterThan(files.count, 40)
        for url in files {
            let model = PreviewLoader.load(url, settings: PeekSettings())
            XCTAssertFalse(model.modes.isEmpty, url.lastPathComponent)
            XCTAssertFalse(model.facts.isEmpty, url.lastPathComponent)
            for mode in model.modes {
                switch mode.body {
                case let .code(text, lines): XCTAssertTrue(text.length > 0 || lines == 0, url.lastPathComponent)
                case let .rich(text): XCTAssertGreaterThan(text.length, 0, url.lastPathComponent)
                case .tree, .table, .archive, .message: break
                }
            }
        }
    }

    func testHealthyFilesAreNotProblems() {
        let healthy = ["code/sample.swift", "markdown/README.md", "data/sample.json", "data/sample.yaml", "data/sample.toml",
                       "data/sample.xml", "data/sample.plist", "data/binary.plist", "tables/sample.csv", "archives/sample.7z",
                       "text/sample.srt", "text/press.log"]
        for path in healthy {
            let model = PreviewLoader.load(fixtures.appendingPathComponent(path), settings: PeekSettings())
            XCTAssertFalse(model.noticeIsProblem, "\(path): \(model.notice ?? "")")
        }
    }

    func testModes() {
        let markdown = PreviewLoader.load(fixtures.appendingPathComponent("markdown/README.md"), settings: PeekSettings())
        XCTAssertEqual(markdown.modes.map(\.title), ["Rendered", "Source"])
        var settings = PeekSettings()
        settings.markdownOpensAsSource = true
        settings.dataOpensAsText = true
        XCTAssertEqual(PreviewLoader.load(fixtures.appendingPathComponent("markdown/README.md"), settings: settings).initialMode, 1)
        let json = PreviewLoader.load(fixtures.appendingPathComponent("data/sample.json"), settings: settings)
        XCTAssertEqual(json.modes.map(\.title), ["Tree", "Text"])
        XCTAssertEqual(json.initialMode, 1)
    }

    func testBrokenJSONShowsTheErrorAndTheText() {
        let model = PreviewLoader.load(fixtures.appendingPathComponent("data/broken.json"), settings: PeekSettings())
        XCTAssertTrue(model.noticeIsProblem)
        XCTAssertTrue(model.notice?.contains("Line 4") == true, model.notice ?? "")
        guard case let .code(text, _) = model.modes[0].body else { return XCTFail("No text") }
        XCTAssertTrue(text.string.contains("\"paper\""))
    }

    func testBinaryWithTextExtensionShowsBytes() {
        let model = PreviewLoader.load(fixtures.appendingPathComponent("edge/not-really.json"), settings: PeekSettings())
        XCTAssertTrue(model.noticeIsProblem)
        XCTAssertEqual(model.modes.first?.title, "Bytes")
    }

    func testEncryptedAndDamagedArchives() {
        let encrypted = PreviewLoader.load(fixtures.appendingPathComponent("archives/encrypted.zip"), settings: PeekSettings())
        XCTAssertTrue(encrypted.notice?.contains("Encrypted") == true)
        let damaged = PreviewLoader.load(fixtures.appendingPathComponent("archives/damaged.zip"), settings: PeekSettings())
        XCTAssertFalse(damaged.modes.isEmpty)
    }

    func testDisabledTypeHandsBackToMacOS() {
        var settings = PeekSettings()
        settings.disabledTypes = [.csv]
        let model = PreviewLoader.load(fixtures.appendingPathComponent("tables/sample.csv"), settings: settings)
        XCTAssertTrue(model.isDisabled)
        XCTAssertFalse(PreviewLoader.load(fixtures.appendingPathComponent("tables/sample.csv"), settings: settings, ignoreDisabled: true).isDisabled)
    }

    func testEmptyFile() {
        let model = PreviewLoader.load(fixtures.appendingPathComponent("edge/empty.json"), settings: PeekSettings())
        guard case let .message(title, _) = model.modes[0].body else { return XCTFail("Expected a message") }
        XCTAssertEqual(title, "This file is empty")
    }

    func testMarkdownLoadsLocalImagesOnly() {
        let style = RenderStyle(settings: PeekSettings())
        let url = fixtures.appendingPathComponent("markdown/README.md")
        let result = MarkdownRenderer(style: style, baseURL: url.deletingLastPathComponent()).render(try! String(contentsOf: url, encoding: .utf8))
        XCTAssertEqual(result.remoteImages, 1)
        XCTAssertEqual(result.missingImages, 0)
        var attachments = 0
        result.text.enumerateAttribute(.attachment, in: NSRange(location: 0, length: result.text.length)) { value, _, _ in if value != nil { attachments += 1 } }
        // The local swatch plus the three task-list check boxes.
        XCTAssertEqual(attachments, 4)
        XCTAssertTrue(result.text.string.contains("Red Hat Mono"))
        XCTAssertTrue(result.text.string.contains("wasn’t loaded"))
    }

    // MARK: Large files and targets

    func testLargeSourceFile() throws {
        let url = largeFixtures.appendingPathComponent("big.swift")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "Run script/make-fixtures.py --large")
        let start = Date()
        let model = PreviewLoader.load(url, settings: PeekSettings())
        let elapsed = Date().timeIntervalSince(start)
        print("PERF big.swift (1 MB) prepared in \(Int(elapsed * 1000)) ms (debug build)")
        XCTAssertNil(model.notice)
    }

    func testHugeLogShowsTheStart() throws {
        let url = largeFixtures.appendingPathComponent("huge.log")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path))
        let start = Date()
        let model = PreviewLoader.load(url, settings: PeekSettings())
        print("PERF huge.log (500 MB) prepared in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
        XCTAssertTrue(model.notice?.hasPrefix("Showing the first 2") == true, model.notice ?? "")
        XCTAssertTrue(model.notice?.contains("of 500") == true, model.notice ?? "")
    }

    func testBigCSV() throws {
        let url = largeFixtures.appendingPathComponent("big.csv")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path))
        let start = Date()
        let model = PreviewLoader.load(url, settings: PeekSettings())
        let elapsed = Date().timeIntervalSince(start)
        print("PERF big.csv (50 MB) first rows in \(Int(elapsed * 1000)) ms")
        XCTAssertLessThan(elapsed, 0.3)
        guard case let .table(table) = model.modes[0].body else { return XCTFail("No table") }
        XCTAssertEqual(table.columnCount, 8)
    }
}

final class ThemeTests: XCTestCase {
    /// Every token colour reaches 4.5:1 on its theme's paper, light and dark.
    func testThemeContrast() {
        for id in ThemeID.allCases {
            let theme = SyntaxTheme.named(id)
            for kind in TokenKind.allCases {
                let ink = theme.hexes(for: kind)
                let lightRatio = Contrast.ratio(ink.light, theme.paperHexes.light)
                let darkRatio = Contrast.ratio(ink.dark, theme.paperHexes.dark)
                XCTAssertGreaterThanOrEqual(lightRatio, 4.5, "\(id) \(kind) light \(lightRatio)")
                XCTAssertGreaterThanOrEqual(darkRatio, 4.5, "\(id) \(kind) dark \(darkRatio)")
                // Code blocks sit on the well colour.
                XCTAssertGreaterThanOrEqual(Contrast.ratio(ink.light, theme.wellHexes.light), 4.5, "\(id) \(kind) light on well")
                XCTAssertGreaterThanOrEqual(Contrast.ratio(ink.dark, theme.wellHexes.dark), 4.5, "\(id) \(kind) dark on well")
            }
        }
    }

    /// App text reaches 4.5:1 and controls 3:1 on every surface, in all four appearances.
    func testInterfaceContrast() {
        func values(_ s: PP.Swatch) -> [UInt32] { [s.light, s.dark, s.lightHigh ?? s.light, s.darkHigh ?? s.dark] }
        for (surfaceName, surface) in PP.Ink.surfaces {
            let backgrounds = values(surface)
            for (name, text) in PP.Ink.texts {
                for (k, fg) in values(text).enumerated() {
                    let ratio = Contrast.ratio(fg, backgrounds[k])
                    XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) on \(surfaceName) [\(k)] \(ratio)")
                }
            }
            for (name, control) in PP.Ink.controls {
                for (k, fg) in values(control).enumerated() {
                    XCTAssertGreaterThanOrEqual(Contrast.ratio(fg, backgrounds[k]), 3, "\(name) control on \(surfaceName) [\(k)]")
                }
            }
        }
    }

    /// Prints the contrast table for docs/design-system.md.
    func testPrintContrastTable() {
        var lines = ["| Theme | Token | Light | Dark |", "| --- | --- | ---: | ---: |"]
        for id in ThemeID.allCases {
            let theme = SyntaxTheme.named(id)
            var worst = (light: 99.0, dark: 99.0)
            for kind in TokenKind.allCases {
                let ink = theme.hexes(for: kind)
                worst.light = min(worst.light, Contrast.ratio(ink.light, theme.paperHexes.light))
                worst.dark = min(worst.dark, Contrast.ratio(ink.dark, theme.paperHexes.dark))
            }
            lines.append(String(format: "| %@ | lowest of all tokens | %.1f | %.1f |", id.title, worst.light, worst.dark))
        }
        print("CONTRAST\n" + lines.joined(separator: "\n"))
    }

    func testFontsAreBundled() {
        XCTAssertTrue(Fonts.registerIfNeeded())
        XCTAssertEqual(PP.Face.text.nsFont(13).fontName, "RedHatText-Regular")
        XCTAssertEqual(Fonts.code(.redHatMono, size: 12, weight: .bold).fontName, "RedHatMono-Bold")
    }
}

@MainActor
final class RenderingTests: XCTestCase {
    func testThumbnailsDrawSomething() throws {
        for path in ["code/sample.swift", "markdown/README.md", "data/sample.json", "tables/sample.csv", "text/press.log", "text/ink.ipynb", "text/sample.srt"] {
            let url = fixtures.appendingPathComponent(path)
            let type = try XCTUnwrap(Detection.type(forFileName: url.lastPathComponent))
            let page = try XCTUnwrap(ThumbnailRenderer.page(for: url, type: type, settings: PeekSettings()), path)
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 230, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            ThumbnailRenderer.draw(page, in: CGRect(x: 0, y: 0, width: 230, height: 300))
            NSGraphicsContext.restoreGraphicsState()
            var dark = 0
            for x in stride(from: 0, to: 230, by: 3) {
                for y in stride(from: 0, to: 300, by: 3) where (rep.colorAt(x: x, y: y)?.brightnessComponent ?? 1) < 0.75 { dark += 1 }
            }
            XCTAssertGreaterThan(dark, 5, "\(path) thumbnail looks blank")
            if let dir = ProcessInfo.processInfo.environment["PEEKPACK_SNAPSHOT_DIR"] {
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("thumbnail-\(url.lastPathComponent).png"))
            }
        }
        XCTAssertNil(ThumbnailRenderer.page(for: fixtures.appendingPathComponent("archives/sample.zip"), type: .archive, settings: PeekSettings()))
    }

    func testCSVTableShowsItsCells() async throws {
        let controller = PreviewViewController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560), styleMask: [.titled], backing: .buffered, defer: true)
        window.contentViewController = controller
        await controller.load(fixtures.appendingPathComponent("tables/sample.csv"), settings: PeekSettings())
        controller.view.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(Self.find(NSTableView.self, in: controller.view))
        XCTAssertEqual(table.numberOfRows, 5)
        XCTAssertEqual(table.numberOfColumns, 7)
        let cell = table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NSTableCellView
        XCTAssertEqual(cell?.textField?.stringValue, "Red Hat Text")
    }

    /// A long file opens at its first line. Quick Look lays the preview out taller than its panel and then
    /// shrinks it; AppKit keeps the bottom edge, so files used to open at (or near) their end. The Markdown
    /// sample shows it offscreen (without the fix it ends 14.5 points down); code needs the real panel.
    func testLongFileOpensAtTheFirstLine() async throws {
        for file in ["markdown/README.md"] {
            let controller = PreviewViewController()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 1600),
                                  styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
            window.contentViewController = controller
            await controller.load(fixtures.appendingPathComponent(file), settings: PeekSettings())
            controller.view.layoutSubtreeIfNeeded()
            window.setContentSize(NSSize(width: 820, height: 260))
            controller.view.layoutSubtreeIfNeeded()
            let scroll = try XCTUnwrap(Self.find(NSScrollView.self, in: controller.view))
            XCTAssertGreaterThan(scroll.documentView?.frame.height ?? 0, scroll.contentView.bounds.height, "\(file) must be taller than the view")
            XCTAssertEqual(scroll.contentView.bounds.origin.y, 0, accuracy: 0.5, file)
            let textView = try XCTUnwrap(scroll.documentView as? NSTextView)
            XCTAssertEqual(textView.selectedRange(), NSRange(location: 0, length: 0))
        }
    }

    /// A table opens with its first row below the column titles, also after Quick Look shrinks the preview.
    func testTableOpensWithItsFirstRowBelowTheHeader() async throws {
        let controller = PreviewViewController()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560), styleMask: [.titled, .resizable], backing: .buffered, defer: true)
        window.contentViewController = controller
        await controller.load(fixtures.appendingPathComponent("tables/sample.csv"), settings: PeekSettings())
        for height in [560.0, 90.0] {
            window.setContentSize(NSSize(width: 820, height: height))
            controller.view.layoutSubtreeIfNeeded()
            let table = try XCTUnwrap(Self.find(NSTableView.self, in: controller.view))
            let header = try XCTUnwrap(table.headerView)
            let firstRow = table.convert(table.rect(ofRow: 0), to: nil)
            let titles = header.convert(header.bounds, to: nil)
            XCTAssertGreaterThan(titles.height, 0)
            XCTAssertLessThanOrEqual(firstRow.maxY, titles.minY + 0.5, "the header covers the first row at height \(height)")
        }
    }

    static func find<T: NSView>(_ type: T.Type, in view: NSView) -> T? {
        if let match = view as? T { return match }
        for sub in view.subviews { if let found = find(type, in: sub) { return found } }
        return nil
    }

    /// Lays out the real preview controller offscreen for every fixture, in light and dark.
    func testPreviewControllerLaysOutEveryFixture() async throws {
        let dir = ProcessInfo.processInfo.environment["PEEKPACK_SNAPSHOT_DIR"].map { URL(fileURLWithPath: $0) }
        for url in fixtureFiles() {
            let controller = PreviewViewController()
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 560), styleMask: [.titled], backing: .buffered, defer: true)
            window.contentViewController = controller
            await controller.load(url, settings: PeekSettings())
            for appearance in [NSAppearance.Name.aqua, .darkAqua] {
                window.appearance = NSAppearance(named: appearance)
                controller.view.frame = NSRect(x: 0, y: 0, width: 820, height: 560)
                controller.view.layoutSubtreeIfNeeded()
                // Tables make their rows when drawn on screen; make the visible ones for the snapshot.
                if let table = Self.find(NSTableView.self, in: controller.view) {
                    for row in 0..<min(table.numberOfRows, 30) { _ = table.rowView(atRow: row, makeIfNecessary: true) }
                    table.layoutSubtreeIfNeeded()
                }
                let rep = try XCTUnwrap(controller.view.bitmapImageRepForCachingDisplay(in: controller.view.bounds))
                controller.view.cacheDisplay(in: controller.view.bounds, to: rep)
                if let dir {
                    let name = url.deletingPathExtension().lastPathComponent + "-" + url.pathExtension + (appearance == .aqua ? "-light" : "-dark")
                    try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("preview-\(name).png"))
                }
            }
            // Every mode can be shown.
            for index in controller.currentModel?.modes.indices ?? 0..<0 { controller.show(mode: index) }
        }
    }
}
