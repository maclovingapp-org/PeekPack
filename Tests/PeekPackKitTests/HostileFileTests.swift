import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PeekPackKit

/// Files made to break a preview, taken all the way to the view: they are read on a background
/// thread (with its small stack), shown and laid out offscreen, within a time a person would wait.
final class HostileFileTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("PeekPackHostileFiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    /// Processor time of this process, so a busy Mac doesn't matter.
    private static func processorTime() -> Duration {
        .nanoseconds(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID))
    }

    @MainActor @discardableResult
    private func preview(_ name: String, _ text: String, within limit: Duration = .seconds(6)) async throws -> PreviewModel {
        let url = folder.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return try await preview(url, within: limit)
    }

    @MainActor @discardableResult
    private func preview(_ url: URL, within limit: Duration = .seconds(6)) async throws -> PreviewModel {
        let controller = PreviewViewController()
        controller.view.frame = NSRect(x: 0, y: 0, width: 860, height: 640)
        let start = Self.processorTime()
        let model = await controller.load(url, settings: PeekSettings())
        let loaded = Self.processorTime() - start
        controller.view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(controller.view.bitmapImageRepForCachingDisplay(in: controller.view.bounds))
        controller.view.cacheDisplay(in: controller.view.bounds, to: bitmap)
        let time = Self.processorTime() - start
        FileHandle.standardError.write(Data("⏱ \(url.lastPathComponent): \(time) (reading \(loaded)), \(model.modes.map(\.title)), \(model.notice ?? "-")\n".utf8))
        XCTAssertLessThan(time, limit, url.lastPathComponent)
        XCTAssertFalse(model.modes.isEmpty)
        return model
    }

    @MainActor func testFrontMatterShapes() async throws {
        for (k, text) in ["---\n---\n", "---\n---", "---\n", "---\r\n---\r\n# Hi\r\n", "---\n\n---\nHi", "---\r\ntitle: x\r\n---\r\n# Hi\r\n"].enumerated() {
            try await preview("front\(k).md", text)
        }
        let model = try await preview("windows.md", "---\r\ntitle: x\r\n---\r\n# Hi\r\n")
        guard case let .rich(text) = model.modes[0].body else { return XCTFail("not rendered") }
        XCTAssertTrue(text.string.hasPrefix("title: x"), text.string)
        XCTAssertTrue(text.string.hasSuffix("Hi"), text.string)
    }

    @MainActor func testDeepMarkdown() async throws {
        let deep = [String(repeating: ">", count: 100_000) + " quote", String(repeating: "- ", count: 50_000) + "item",
                    String(repeating: "*a **b ", count: 20_000) + String(repeating: "** *", count: 20_000), String(repeating: "[", count: 100_000)]
        for (k, text) in deep.enumerated() { try await preview("deep\(k).md", text) }
        let model = try await preview("quotes.md", deep[0])
        XCTAssertEqual(model.modes.map(\.title), ["Source"])
        let fine = try await preview("fine.md", String(repeating: "> ", count: 20) + "quote")
        XCTAssertEqual(fine.modes.count, 2)
    }

    @MainActor func testManyPicturesInMarkdown() async throws {
        let picture = folder.appendingPathComponent("big.png")
        let context = CGContext(data: nil, width: 3000, height: 2500, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 3000, height: 2500))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(picture as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        try await preview("pictures.md", String(repeating: "![x](big.png)\n\n", count: 3_000))
        // Still drawn: a large picture is only made smaller.
        let image = try XCTUnwrap(PreviewImage.load(picture, maxBytes: 1 << 24))
        XCTAssertEqual(image.size, NSSize(width: 3000, height: 2500))
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 30, pixelsHigh: 25, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: NSRect(x: 0, y: 0, width: 30, height: 25))
        NSGraphicsContext.restoreGraphicsState()
        XCTAssertGreaterThan(bitmap.colorAt(x: 15, y: 12)?.redComponent ?? 0, 0.9)
    }

    /// A named pipe never ends, and reading one waits for a writer that never comes.
    @MainActor func testPipeNamedLikeAPicture() async throws {
        XCTAssertEqual(mkfifo(folder.appendingPathComponent("pipe.png").path, 0o600), 0)
        try await preview("pipe.md", "![x](pipe.png)")
        XCTAssertEqual(mkfifo(folder.appendingPathComponent("pipe.zip").path, 0o600), 0)
        try await preview(folder.appendingPathComponent("pipe.zip"))
    }

    @MainActor func testLongMarkdown() async throws {
        try await preview("paragraphs.md", String(repeating: "Some *words* here.\n\n", count: 40_000), within: .seconds(20))
        try await preview("list.md", String(repeating: "- item\n", count: 40_000), within: .seconds(20))
    }

    @MainActor func testNestedMinifiedJSON() async throws {
        let one = String(repeating: "[", count: 150) + String(repeating: "]", count: 150)
        try await preview("nested.json", "[" + Array(repeating: one, count: 15_000).joined(separator: ",") + "]", within: .seconds(20))
    }

    @MainActor func testAliasBombShowsItsText() async throws {
        var yaml = "a0: &a0 [x,x,x,x,x,x,x,x,x,x]\n"
        for level in 1...9 { yaml += "a\(level): &a\(level) [" + Array(repeating: "*a\(level - 1)", count: 10).joined(separator: ",") + "]\n" }
        let model = try await preview("laughs.yaml", yaml)
        XCTAssertEqual(model.modes.map(\.title), ["Text"])
        XCTAssertFalse(model.noticeIsProblem)
    }

    @MainActor func testOneVeryLongLine() async throws {
        try await preview("line.js", String(repeating: "a=1;", count: 500_000), within: .seconds(8))
        try await preview("line.txt.log", String(repeating: "word ", count: 400_000), within: .seconds(15))
    }

    @MainActor func testTableWithManyColumns() async throws {
        let model = try await preview("wide.csv", String(repeating: "a,", count: 200_000) + "\n" + String(repeating: "1,", count: 200_000), within: .seconds(15))
        XCTAssertTrue(model.notice?.contains("columns") == true)
    }

    @MainActor func testManyCues() async throws {
        try await preview("cues.srt", (0..<150_000).map { "\($0)\n00:00:01,000 --> 00:00:02,000\nHi\n\n" }.joined(), within: .seconds(15))
        try await preview("times.srt", "1\n1e300:00 --> 1e300:00\nHi\n")
    }

    @MainActor func testNotebookWithManyCells() async throws {
        let cell = "{\"cell_type\":\"code\",\"source\":\"x = 1\",\"outputs\":[]}"
        try await preview("cells.ipynb", "{\"cells\":[" + Array(repeating: cell, count: 5_000).joined(separator: ",") + "]}", within: .seconds(20))
        try await preview("quotes.ipynb", "{\"cells\":[{\"cell_type\":\"markdown\",\"source\":\"" + String(repeating: ">", count: 50_000) + "\"}]}")
    }

    func testLinesAreCountedInWindowsFiles() {
        XCTAssertEqual(PreviewLoader.lineCount("a\r\nb\r\n"), 2)
        XCTAssertEqual(PreviewLoader.lineCount("a\nb\n"), 2)
        XCTAssertEqual(PreviewLoader.lineCount("a\nb"), 2)
        XCTAssertEqual("#!/bin/sh\r\necho".firstLineOfText, "#!/bin/sh")
    }
}
