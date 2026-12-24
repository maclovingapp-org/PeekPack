import AppKit
import Markdown

/// Renders Markdown (CommonMark plus GitHub tables, task lists and strikethrough) to an
/// attributed string for a TextKit 1 text view. Nothing is fetched or run: remote images are
/// named, not loaded, and HTML is shown as text.
public struct MarkdownRenderer {
    let style: RenderStyle
    /// The folder local images are resolved against.
    let baseURL: URL?
    /// Largest local image that is loaded.
    static let maxImageBytes = 24 * 1024 * 1024

    public init(style: RenderStyle, baseURL: URL?) {
        self.style = style
        self.baseURL = baseURL
    }

    public struct Result {
        public var text: NSAttributedString
        public var headingCount: Int
        public var remoteImages: Int
        public var missingImages: Int
    }

    public func render(_ source: String) -> Result {
        var state = State()
        let out = NSMutableAttributedString()
        var body = source
        // YAML front matter is shown as a code block.
        if source.hasPrefix("---\n") || source.hasPrefix("---\r\n") {
            // The closing line can follow the opening one at once, so the search starts at its line break.
            let start = source.index(source.startIndex, offsetBy: 3)
            let lineBreak = source.hasPrefix("---\n") ? "\n" : "\r\n"
            if let end = source.range(of: lineBreak + "---", range: start..<source.endIndex) {
                let yaml = String(source[start..<end.lowerBound].dropFirst())
                if !yaml.isEmpty { appendCodeBlock(yaml, language: "yaml", into: out, state: &state) }
                body = String(source[end.upperBound...].drop(while: { !$0.isNewline }).dropFirst())
            }
        }
        let document = Document(parsing: body, options: [])
        for child in document.children { appendBlock(child, into: out, state: &state) }
        // Trim the trailing paragraph break.
        while out.length > 0, out.string.hasSuffix("\n") { out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1)) }
        return Result(text: out, headingCount: state.headings, remoteImages: state.remoteImages, missingImages: state.missingImages)
    }

    struct Inline {
        var bold = false
        var italic = false
        var mono = false
        var strike = false
        var link: URL?
        var color: NSColor?
        var size: CGFloat?
        var displayWeight: NSFont.Weight?
    }

    struct State {
        var listDepth = 0
        var quoteDepth = 0
        var headings = 0
        var remoteImages = 0
        var missingImages = 0
        var blocks: [NSTextBlock] = []
        /// Pictures already read, so one used many times is read once.
        var pictures: [URL: NSImage?] = [:]
    }

    /// Different pictures read for one document.
    static let maxPictures = 200

    // MARK: Paragraph styles

    func paragraph(spacingBefore: CGFloat = 0, after: CGFloat = 10, indent: CGFloat = 0, firstIndent: CGFloat? = nil, alignment: NSTextAlignment = .natural, blocks: [NSTextBlock] = []) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacingBefore = spacingBefore
        p.paragraphSpacing = after
        p.lineHeightMultiple = 1.28
        p.headIndent = indent
        p.firstLineHeadIndent = firstIndent ?? indent
        p.alignment = alignment
        p.textBlocks = blocks
        if indent > 0 { p.tabStops = [NSTextTab(textAlignment: .left, location: indent)] }
        return p
    }

    func font(_ inline: Inline) -> NSFont {
        if inline.mono {
            return style.codeFont(inline.bold ? .bold : inline.italic ? .italic : .regular).withSize((inline.size ?? style.readingSize) - 1)
        }
        let size = inline.size ?? style.readingSize
        if let weight = inline.displayWeight { return Fonts.display(size: size, weight: weight) }
        return Fonts.reading(size: size, weight: inline.bold ? .bold : .regular, italic: inline.italic)
    }

    func attributes(_ inline: Inline, paragraph: NSParagraphStyle) -> [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [
            .font: font(inline),
            .foregroundColor: inline.color ?? style.theme.ink,
            .paragraphStyle: paragraph,
        ]
        if inline.strike { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if inline.mono { a[.backgroundColor] = style.theme.well }
        if let link = inline.link {
            a[.foregroundColor] = style.theme.link
            a[.underlineStyle] = NSUnderlineStyle.single.rawValue
            if ["http", "https", "mailto"].contains(link.scheme?.lowercased() ?? "") { a[.link] = link }
        }
        return a
    }

    // MARK: Blocks

    func appendBlock(_ markup: Markup, into out: NSMutableAttributedString, state: inout State) {
        let indent = CGFloat(state.listDepth) * 22
        let quoteColour: NSColor? = state.quoteDepth > 0 ? style.theme.muted : nil
        switch markup {
        case let heading as Heading:
            state.headings += 1
            let sizes: [CGFloat] = [1.75, 1.42, 1.18, 1.05, 1, 0.92]
            let level = min(max(heading.level, 1), 6)
            var inline = Inline()
            inline.size = (style.readingSize * sizes[level - 1]).rounded()
            inline.displayWeight = level <= 2 ? .black : .bold
            inline.color = level == 1 ? style.theme.ink : nil
            var blocks = state.blocks
            if level <= 2 {
                // A hairline under the two largest headings, like a rule on a specimen sheet.
                let block = NSTextBlock()
                block.setContentWidth(100, type: .percentageValueType)
                block.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
                block.setBorderColor(style.theme.rule, for: .maxY)
                block.setWidth(6, type: .absoluteValueType, for: .padding, edge: .maxY)
                blocks.append(block)
            }
            let p = paragraph(spacingBefore: out.length == 0 ? 0 : (level <= 2 ? 22 : 14), after: level <= 2 ? 12 : 6, indent: indent, blocks: blocks)
            inlines(heading.children, inline, p, into: out, state: &state)
            out.append(NSAttributedString(string: "\n", attributes: attributes(inline, paragraph: p)))

        case let para as Paragraph:
            var inline = Inline()
            inline.color = quoteColour
            let p = paragraph(indent: indent, blocks: state.blocks)
            inlines(para.children, inline, p, into: out, state: &state)
            out.append(NSAttributedString(string: "\n", attributes: attributes(inline, paragraph: p)))

        case let code as CodeBlock:
            appendCodeBlock(code.code, language: code.language, into: out, state: &state)

        case let html as HTMLBlock:
            appendCodeBlock(html.rawHTML, language: "html", into: out, state: &state)

        case let quote as BlockQuote:
            let block = NSTextBlock()
            block.setContentWidth(100, type: .percentageValueType)
            block.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
            block.setBorderColor(style.theme.accent, for: .minX)
            block.setWidth(14, type: .absoluteValueType, for: .padding, edge: .minX)
            block.setWidth(2, type: .absoluteValueType, for: .padding, edge: .minY)
            block.setWidth(2, type: .absoluteValueType, for: .padding, edge: .maxY)
            state.blocks.append(block)
            state.quoteDepth += 1
            for child in quote.children { appendBlock(child, into: out, state: &state) }
            state.quoteDepth -= 1
            state.blocks.removeLast()
            out.append(NSAttributedString(string: "\n", attributes: [.font: Fonts.reading(size: 4), .paragraphStyle: paragraph(after: 0)]))

        case let list as UnorderedList:
            appendList(Array(list.listItems), ordered: false, start: 1, into: out, state: &state)

        case let list as OrderedList:
            appendList(Array(list.listItems), ordered: true, start: Int(list.startIndex), into: out, state: &state)

        case is ThematicBreak:
            let block = NSTextBlock()
            block.setContentWidth(100, type: .percentageValueType)
            block.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
            block.setBorderColor(style.theme.rule, for: .maxY)
            let p = paragraph(spacingBefore: 6, after: 16, blocks: state.blocks + [block])
            out.append(NSAttributedString(string: "\u{00A0}\n", attributes: [.font: Fonts.reading(size: 6), .paragraphStyle: p]))

        case let table as Markdown.Table:
            appendTable(table, into: out, state: &state)

        default:
            // Anything else (block directives and the like) as plain text.
            let p = paragraph(indent: indent, blocks: state.blocks)
            out.append(NSAttributedString(string: markup.format() + "\n", attributes: attributes(Inline(), paragraph: p)))
        }
    }

    func appendList(_ items: [ListItem], ordered: Bool, start: Int, into out: NSMutableAttributedString, state: inout State) {
        state.listDepth += 1
        let depth = state.listDepth
        let indent = CGFloat(depth) * 22
        for (offset, item) in items.enumerated() {
            let marker: NSAttributedString
            let p = paragraph(after: 4, indent: indent, firstIndent: indent - 22, blocks: state.blocks)
            var inline = Inline()
            inline.color = state.quoteDepth > 0 ? style.theme.muted : nil
            if let checkbox = item.checkbox {
                let attachment = NSTextAttachment()
                attachment.image = Self.checkboxImage(checked: checkbox == .checked, colour: style.theme.accent, size: style.readingSize)
                let size = style.readingSize
                attachment.bounds = CGRect(x: 0, y: -2, width: size, height: size)
                let m = NSMutableAttributedString(attachment: attachment)
                m.addAttributes([.paragraphStyle: p], range: NSRange(location: 0, length: m.length))
                m.append(NSAttributedString(string: "\t", attributes: attributes(inline, paragraph: p)))
                marker = m
                if checkbox == .checked { inline.color = style.theme.muted }
            } else {
                let text = ordered ? "\(start + offset)." : (depth % 2 == 1 ? "•" : "–")
                var markInline = inline
                markInline.color = style.theme.accent
                markInline.mono = ordered
                var a = attributes(markInline, paragraph: p)
                a[.backgroundColor] = nil
                marker = NSAttributedString(string: text + "\t", attributes: a)
            }
            out.append(marker)
            var first = true
            for child in item.children {
                if let para = child as? Paragraph, first {
                    inlines(para.children, inline, p, into: out, state: &state)
                    out.append(NSAttributedString(string: "\n", attributes: attributes(inline, paragraph: p)))
                } else {
                    appendBlock(child, into: out, state: &state)
                }
                first = false
            }
        }
        state.listDepth -= 1
        if depth == 1 {
            // Space after the whole list.
            out.append(NSAttributedString(string: "\n", attributes: [.font: Fonts.reading(size: 4), .paragraphStyle: paragraph(after: 0)]))
        }
    }

    func appendCodeBlock(_ code: String, language name: String?, into out: NSMutableAttributedString, state: inout State) {
        let block = NSTextBlock()
        block.setContentWidth(100, type: .percentageValueType)
        block.backgroundColor = style.theme.well
        for edge in [NSRectEdge.minX, .maxX] { block.setWidth(12, type: .absoluteValueType, for: .padding, edge: edge) }
        for edge in [NSRectEdge.minY, .maxY] { block.setWidth(9, type: .absoluteValueType, for: .padding, edge: edge) }
        let p = NSMutableParagraphStyle()
        p.textBlocks = state.blocks + [block]
        p.lineHeightMultiple = 1.15
        p.paragraphSpacing = 0
        p.headIndent = CGFloat(state.listDepth) * 22
        p.firstLineHeadIndent = p.headIndent
        var text = code
        while text.hasSuffix("\n") { text.removeLast() }
        let language = name.flatMap { Language.forFile(named: "x." + $0.lowercased()) ?? Language.named($0.lowercased()) } ?? Language.plain
        let highlighted = NSMutableAttributedString(attributedString: CodeRenderer.attributed(text + "\n", language: language, style: style))
        highlighted.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: highlighted.length))
        out.append(highlighted)
        out.append(NSAttributedString(string: "\n", attributes: [.font: Fonts.reading(size: 6), .paragraphStyle: paragraph(after: 0, blocks: state.blocks)]))
    }

    func appendTable(_ table: Markdown.Table, into out: NSMutableAttributedString, state: inout State) {
        let columns = max(table.maxColumnCount, 1)
        let textTable = NSTextTable()
        textTable.numberOfColumns = columns
        textTable.collapsesBorders = true
        textTable.hidesEmptyCells = false
        textTable.layoutAlgorithm = .automaticLayoutAlgorithm
        textTable.setContentWidth(100, type: .percentageValueType)
        let alignments = table.columnAlignments
        var rows: [(cells: [Markdown.Table.Cell], header: Bool)] = [(Array(table.head.cells), true)]
        for row in table.body.rows { rows.append((Array(row.cells), false)) }
        for (rowIndex, row) in rows.enumerated() {
            for column in 0..<columns {
                let cell = NSTextTableBlock(table: textTable, startingRow: rowIndex, rowSpan: 1, startingColumn: column, columnSpan: 1)
                cell.setWidth(1, type: .absoluteValueType, for: .border, edge: .maxY)
                cell.setBorderColor(row.header ? style.theme.ink : style.theme.rule, for: .maxY)
                for edge in [NSRectEdge.minX, .maxX] { cell.setWidth(8, type: .absoluteValueType, for: .padding, edge: edge) }
                for edge in [NSRectEdge.minY, .maxY] { cell.setWidth(5, type: .absoluteValueType, for: .padding, edge: edge) }
                if !row.header && rowIndex % 2 == 0 { cell.backgroundColor = style.theme.well.withAlphaComponent(0.55) }
                let alignment: NSTextAlignment = switch column < alignments.count ? alignments[column] : nil {
                case .center?: .center
                case .right?: .right
                default: .natural
                }
                let p = NSMutableParagraphStyle()
                p.textBlocks = state.blocks + [cell]
                p.alignment = alignment
                p.lineHeightMultiple = 1.15
                var inline = Inline()
                inline.bold = row.header
                inline.size = style.readingSize - 1
                if column < row.cells.count {
                    inlines(row.cells[column].children, inline, p, into: out, state: &state)
                }
                out.append(NSAttributedString(string: "\n", attributes: attributes(inline, paragraph: p)))
            }
        }
        out.append(NSAttributedString(string: "\n", attributes: [.font: Fonts.reading(size: 6), .paragraphStyle: paragraph(after: 4, blocks: state.blocks)]))
    }

    // MARK: Inlines

    func inlines(_ children: MarkupChildren, _ inline: Inline, _ p: NSParagraphStyle, into out: NSMutableAttributedString, state: inout State) {
        for child in children { self.inline(child, inline, p, into: out, state: &state) }
    }

    func inline(_ markup: Markup, _ inline: Inline, _ p: NSParagraphStyle, into out: NSMutableAttributedString, state: inout State) {
        switch markup {
        case let text as Markdown.Text:
            out.append(NSAttributedString(string: text.string, attributes: attributes(inline, paragraph: p)))
        case let strong as Strong:
            var i = inline; i.bold = true
            inlines(strong.children, i, p, into: out, state: &state)
        case let emphasis as Emphasis:
            var i = inline; i.italic = true
            inlines(emphasis.children, i, p, into: out, state: &state)
        case let strike as Strikethrough:
            var i = inline; i.strike = true
            inlines(strike.children, i, p, into: out, state: &state)
        case let code as InlineCode:
            var i = inline; i.mono = true
            out.append(NSAttributedString(string: "\u{2009}" + code.code + "\u{2009}", attributes: attributes(i, paragraph: p)))
        case let link as Markdown.Link:
            var i = inline; i.link = link.destination.flatMap(URL.init(string:))
            inlines(link.children, i, p, into: out, state: &state)
        case let image as Markdown.Image:
            appendImage(image, inline, p, into: out, state: &state)
        case is SoftBreak:
            out.append(NSAttributedString(string: " ", attributes: attributes(inline, paragraph: p)))
        case is LineBreak:
            out.append(NSAttributedString(string: "\u{2028}", attributes: attributes(inline, paragraph: p)))
        case let html as InlineHTML:
            var i = inline; i.mono = true; i.color = style.theme.muted
            out.append(NSAttributedString(string: html.rawHTML, attributes: attributes(i, paragraph: p)))
        default:
            out.append(NSAttributedString(string: markup.format(), attributes: attributes(inline, paragraph: p)))
        }
    }

    func appendImage(_ image: Markdown.Image, _ inline: Inline, _ p: NSParagraphStyle, into out: NSMutableAttributedString, state: inout State) {
        let alt = image.plainText.isEmpty ? (image.source ?? "image") : image.plainText
        guard let source = image.source, !source.isEmpty else { return }
        let lower = source.lowercased()
        var note = Inline()
        note.italic = true
        note.color = style.theme.muted
        note.size = style.readingSize - 2
        if lower.hasPrefix("http:") || lower.hasPrefix("https:") || lower.hasPrefix("//") || lower.hasPrefix("data:") {
            state.remoteImages += 1
            out.append(NSAttributedString(string: "[Image “\(alt)” is online and wasn’t loaded]", attributes: attributes(note, paragraph: p)))
            return
        }
        let path = source.removingPercentEncoding ?? source
        let url: URL? = path.hasPrefix("/") ? URL(fileURLWithPath: path) : baseURL.map { URL(fileURLWithPath: path, relativeTo: $0).standardizedFileURL }
        let allowed = ["png", "jpg", "jpeg", "gif", "heic", "webp", "tif", "tiff", "bmp", "svg", "pdf", "icns"]
        guard let url, allowed.contains(url.pathExtension.lowercased()), let picture = picture(at: url, state: &state) else {
            state.missingImages += 1
            out.append(NSAttributedString(string: "[Image “\(alt)” can’t be shown here]", attributes: attributes(note, paragraph: p)))
            return
        }
        let attachment = NSTextAttachment()
        attachment.image = picture
        let maxWidth: CGFloat = 640
        let scale = min(1, maxWidth / picture.size.width)
        attachment.bounds = CGRect(x: 0, y: 0, width: picture.size.width * scale, height: picture.size.height * scale)
        let a = NSMutableAttributedString(attachment: attachment)
        a.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: a.length))
        a.addAttribute(.toolTip, value: alt, range: NSRange(location: 0, length: a.length))
        out.append(a)
    }

    func picture(at url: URL, state: inout State) -> NSImage? {
        if let known = state.pictures[url] { return known }
        guard state.pictures.count < Self.maxPictures else { return nil }
        let picture = PreviewImage.load(url, maxBytes: Self.maxImageBytes)
        state.pictures[url] = .some(picture)
        return picture
    }

    /// A square check box drawn in the theme's ink, ticked in its accent.
    static func checkboxImage(checked: Bool, colour: NSColor, size: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let box = rect.insetBy(dx: 1.5, dy: 1.5)
            let path = NSBezierPath(roundedRect: box, xRadius: 1.5, yRadius: 1.5)
            path.lineWidth = 1.5
            colour.setStroke()
            path.stroke()
            if checked {
                colour.setFill()
                path.fill()
                let tick = NSBezierPath()
                tick.move(to: NSPoint(x: box.minX + box.width * 0.22, y: box.midY))
                tick.line(to: NSPoint(x: box.minX + box.width * 0.43, y: box.minY + box.height * 0.26))
                tick.line(to: NSPoint(x: box.maxX - box.width * 0.18, y: box.maxY - box.height * 0.24))
                tick.lineWidth = 1.8
                tick.lineCapStyle = .round
                tick.lineJoinStyle = .round
                PP.Ink.onRed.setStroke()
                tick.stroke()
            }
            return true
        }
    }
}
