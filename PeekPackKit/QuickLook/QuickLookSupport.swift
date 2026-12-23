import AppKit
import QuickLookThumbnailing
import QuickLookUI

/// The base of every PeekPack preview extension's principal class.
@MainActor
open class QuickLookPreviewController: NSViewController, QLPreviewingController {
    private let preview = PreviewViewController()

    public override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    open override func loadView() {
        addChild(preview)
        view = preview.view
        preferredContentSize = NSSize(width: 860, height: 640)
    }

    /// Reads the settings the app shares, prepares the preview, and hands the file back to macOS
    /// (by failing) when its type is turned off in PeekPack.
    public func preparePreviewOfFile(at url: URL) async throws {
        Fonts.registerIfNeeded()
        _ = view
        let settings = SettingsStore().load()
        let model = await preview.load(url, settings: settings)
        if model.isDisabled {
            throw CocoaError(.featureUnsupported)
        }
        if let first = model.modes.first, case .table = first.body {
            preferredContentSize = NSSize(width: 960, height: 640)
        }
    }
}

/// Draws Finder thumbnails: the first part of the file set on a sheet of paper.
open class PeekThumbnailProvider: QLThumbnailProvider {
    public override init() { super.init() }

    open override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        let url = request.fileURL
        let settings = SettingsStore().load()
        guard let type = Detection.type(forFileName: url.lastPathComponent), type.hasThumbnail, settings.isEnabled(type) else {
            handler(nil, CocoaError(.featureUnsupported))
            return
        }
        guard let page = ThumbnailRenderer.page(for: url, type: type, settings: settings) else {
            handler(nil, CocoaError(.fileReadCorruptFile))
            return
        }
        let maximum = request.maximumSize
        // Portrait sheet, like a printed page.
        let aspect = ThumbnailRenderer.pageSize.width / ThumbnailRenderer.pageSize.height
        let height = maximum.height
        let width = min(maximum.width, height * aspect)
        let size = CGSize(width: width, height: width / aspect)
        let reply = QLThumbnailReply(contextSize: size) { () -> Bool in
            ThumbnailRenderer.draw(page, in: CGRect(origin: .zero, size: size))
            return true
        }
        let ext = url.pathExtension.uppercased()
        reply.extensionBadge = ext.isEmpty ? (type == .sourceCode ? "TEXT" : type.title.uppercased()) : String(ext.prefix(5))
        handler(reply, nil)
    }
}

/// Content of a thumbnail page, ready to draw on any thread.
public struct ThumbnailPage: @unchecked Sendable {
    public enum Content {
        case text(NSAttributedString)
        case table(header: [String], rows: [[String]])
    }
    public let content: Content
    public let paper: UInt32
    public let ink: UInt32
    public let rule: UInt32
}

public enum ThumbnailRenderer {
    /// The sheet the content is set on, in points, before it is scaled to the thumbnail.
    public static let pageSize = CGSize(width: 460, height: 600)

    public static func page(for url: URL, type: SpecimenType, settings: PeekSettings) -> ThumbnailPage? {
        var thumbSettings = settings
        thumbSettings.fontSize = 11
        thumbSettings.wrapLines = true
        let style = RenderStyle(settings: thumbSettings)
        let light = style.theme.paperHexes.light
        let ink = style.theme.hexes(for: .plain).light
        let rule = 0xD9D0BD as UInt32
        switch type {
        case .csv, .tsv:
            guard let table = try? CSVTable(url: url, delimiterHint: type == .tsv ? 9 : nil) else { return nil }
            table.indexMore(rows: 40)
            let rows = (0..<min(table.rowCount, 40)).map { table.row($0) }
            return ThumbnailPage(content: .table(header: table.header, rows: rows), paper: light, ink: ink, rule: rule)
        case .archive:
            return nil
        default:
            let model = PreviewLoader.load(url, settings: thumbSettings, ignoreDisabled: true)
            guard let mode = model.modes.indices.contains(model.initialMode) ? model.modes[model.initialMode] : model.modes.first else { return nil }
            var text: NSAttributedString?
            switch mode.body {
            case let .code(t, _), let .rich(t): text = t
            case .tree:
                // A data file's thumbnail shows its text.
                if let textMode = model.modes.first(where: { if case .code = $0.body { return true } else { return false } }),
                   case let .code(t, _) = textMode.body { text = t }
            default: text = nil
            }
            guard let text else { return nil }
            // Only the first part is ever laid out.
            let cut = (text.string as NSString).length > 6000 ? text.attributedSubstring(from: NSRange(location: 0, length: 6000)) : text
            return ThumbnailPage(content: .text(cut), paper: light, ink: ink, rule: rule)
        }
    }

    /// Draws a page into the current context, scaled to `rect`. Always the light version: a
    /// thumbnail is a picture of paper.
    public static func draw(_ page: ThumbnailPage, in rect: CGRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            context.saveGState()
            let scale = rect.width / pageSize.width
            context.setFillColor(NSColor(hex: page.paper).cgColor)
            context.fill(rect)
            context.translateBy(x: rect.minX, y: rect.minY + rect.height)
            context.scaleBy(x: scale, y: -scale)
            let flipped = NSGraphicsContext(cgContext: context, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = flipped
            let inset: CGFloat = 26
            let area = CGRect(x: inset, y: inset, width: pageSize.width - inset * 2, height: pageSize.height - inset * 2)
            switch page.content {
            case let .text(text):
                let storage = NSTextStorage(attributedString: text)
                let layout = NSLayoutManager()
                storage.addLayoutManager(layout)
                let container = NSTextContainer(size: area.size)
                container.lineFragmentPadding = 0
                layout.addTextContainer(container)
                let glyphs = layout.glyphRange(for: container)
                layout.drawBackground(forGlyphRange: glyphs, at: area.origin)
                layout.drawGlyphs(forGlyphRange: glyphs, at: area.origin)
            case let .table(header, rows):
                drawTable(header: header, rows: rows, in: area, page: page)
            }
            NSGraphicsContext.restoreGraphicsState()
            context.restoreGState()
        }
    }

    static func drawTable(header: [String], rows: [[String]], in area: CGRect, page: ThumbnailPage) {
        let columns = max(1, min(header.count, 5))
        let width = area.width / CGFloat(columns)
        let rowHeight: CGFloat = 20
        let bold: [NSAttributedString.Key: Any] = [.font: Fonts.reading(size: 11, weight: .bold), .foregroundColor: NSColor(hex: page.ink)]
        let plain: [NSAttributedString.Key: Any] = [.font: Fonts.code(.redHatMono, size: 10), .foregroundColor: NSColor(hex: page.ink)]
        func row(_ cells: [String], y: CGFloat, attributes: [NSAttributedString.Key: Any]) {
            for c in 0..<columns where c < cells.count {
                let r = CGRect(x: area.minX + CGFloat(c) * width + 3, y: y + 3, width: width - 6, height: rowHeight - 4)
                (cells[c] as NSString).draw(with: r, options: [.truncatesLastVisibleLine, .usesLineFragmentOrigin], attributes: attributes)
            }
        }
        row(header, y: area.minY, attributes: bold)
        NSColor(hex: page.ink).setFill()
        CGRect(x: area.minX, y: area.minY + rowHeight, width: area.width, height: 1.5).fill()
        var y = area.minY + rowHeight + 2
        for (k, cells) in rows.enumerated() where y + rowHeight <= area.maxY {
            if k % 2 == 1 {
                NSColor(hex: page.rule).withAlphaComponent(0.45).setFill()
                CGRect(x: area.minX, y: y, width: area.width, height: rowHeight).fill()
            }
            row(cells, y: y, attributes: plain)
            y += rowHeight
        }
    }
}
