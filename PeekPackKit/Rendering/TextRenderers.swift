import AppKit

/// Subtitles as a readable list: the time in small mono figures, then the line.
public enum SubtitleRenderer {
    public static func attributed(_ cues: [SubtitleCue], style: RenderStyle) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let timeParagraph = NSMutableParagraphStyle()
        timeParagraph.paragraphSpacingBefore = 12
        timeParagraph.paragraphSpacing = 2
        let textParagraph = NSMutableParagraphStyle()
        textParagraph.lineHeightMultiple = 1.25
        textParagraph.paragraphSpacing = 0
        let timeAttributes: [NSAttributedString.Key: Any] = [
            .font: style.codeFont().withSize(max(9, style.codeSize - 1)),
            .foregroundColor: style.theme.muted,
            .paragraphStyle: timeParagraph,
        ]
        let numberAttributes: [NSAttributedString.Key: Any] = [
            .font: style.codeFont(.medium).withSize(max(9, style.codeSize - 1)),
            .foregroundColor: style.theme.accent,
            .paragraphStyle: timeParagraph,
        ]
        let textAttributes: [NSAttributedString.Key: Any] = [
            .font: Fonts.reading(size: style.readingSize + 1),
            .foregroundColor: style.theme.ink,
            .paragraphStyle: textParagraph,
        ]
        for cue in cues {
            out.append(NSAttributedString(string: String(format: "%3d  ", cue.index), attributes: numberAttributes))
            out.append(NSAttributedString(string: "\(SubtitleReader.format(cue.start))  →  \(SubtitleReader.format(cue.end))\n", attributes: timeAttributes))
            out.append(NSAttributedString(string: cue.text + "\n", attributes: textAttributes))
        }
        return out
    }
}

/// A notebook as its cells: Markdown rendered, code coloured, saved outputs below. Nothing is run.
public enum NotebookRenderer {
    public static func attributed(_ notebook: Notebook, style: RenderStyle, baseURL: URL?) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let language = Language.forFile(named: "x." + extensionFor(notebook.language)) ?? Language.named(notebook.language) ?? Language.named("python")!
        let markdown = MarkdownRenderer(style: style, baseURL: baseURL)
        for (index, cell) in notebook.cells.enumerated() {
            if index > 0 { out.append(spacer(10)) }
            switch cell.kind {
            case .markdown where MarkdownDepth.isTooDeep(cell.source):
                out.append(codeBlock(cell.source, language: Language.plain, style: style, background: style.theme.paper, border: style.theme.rule))
            case .markdown:
                out.append(markdown.render(cell.source).text)
                out.append(NSAttributedString(string: "\n"))
            case .raw:
                out.append(codeBlock(cell.source, language: Language.plain, style: style, background: style.theme.paper, border: style.theme.rule))
            case .code:
                let prompt = cell.executionCount.map { "In [\($0)]" } ?? "In [ ]"
                out.append(label(prompt, style: style, colour: style.theme.accent))
                out.append(codeBlock(cell.source, language: language, style: style, background: style.theme.well, border: nil))
                for output in cell.outputs { append(output, to: out, style: style, count: cell.executionCount) }
            }
        }
        return out
    }

    static func extensionFor(_ language: String) -> String {
        switch language.lowercased() {
        case "python", "python3", "ipython": "py"
        case "r": "r"
        case "julia": "jl"
        case "javascript", "node": "js"
        case "typescript": "ts"
        case "scala": "scala"
        case "ruby": "rb"
        case "bash", "sh": "sh"
        case "rust": "rs"
        case "go": "go"
        case "c++", "cpp": "cpp"
        case "sql": "sql"
        default: language.lowercased()
        }
    }

    static func spacer(_ height: CGFloat) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.minimumLineHeight = height
        p.maximumLineHeight = height
        return NSAttributedString(string: "\n", attributes: [.paragraphStyle: p, .font: Fonts.reading(size: 2)])
    }

    static func label(_ text: String, style: RenderStyle, colour: NSColor) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacing = 3
        return NSAttributedString(string: text + "\n", attributes: [
            .font: style.codeFont(.medium).withSize(max(9, style.codeSize - 2)),
            .foregroundColor: colour,
            .paragraphStyle: p,
            .kern: 0.4,
        ])
    }

    static func codeBlock(_ code: String, language: Language, style: RenderStyle, background: NSColor, border: NSColor?) -> NSAttributedString {
        let block = NSTextBlock()
        block.setContentWidth(100, type: .percentageValueType)
        block.backgroundColor = background
        for edge in [NSRectEdge.minX, .maxX] { block.setWidth(12, type: .absoluteValueType, for: .padding, edge: edge) }
        for edge in [NSRectEdge.minY, .maxY] { block.setWidth(8, type: .absoluteValueType, for: .padding, edge: edge) }
        if let border {
            for edge in [NSRectEdge.minX, .maxX, .minY, .maxY] { block.setWidth(1, type: .absoluteValueType, for: .border, edge: edge) }
            block.setBorderColor(border)
        }
        var text = code
        while text.hasSuffix("\n") { text.removeLast() }
        if text.isEmpty { text = " " }
        let result = NSMutableAttributedString(attributedString: CodeRenderer.attributed(text + "\n", language: language, style: style))
        let p = NSMutableParagraphStyle()
        p.textBlocks = [block]
        p.lineHeightMultiple = 1.15
        result.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: result.length))
        return result
    }

    static func append(_ output: Notebook.Output, to out: NSMutableAttributedString, style: RenderStyle, count: Int?) {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.15
        p.paragraphSpacingBefore = 4
        p.headIndent = 12
        p.firstLineHeadIndent = 12
        var a: [NSAttributedString.Key: Any] = [.font: style.codeFont(), .foregroundColor: style.theme.ink, .paragraphStyle: p]
        switch output {
        case let .stream(name, text):
            if name == "stderr" { a[.foregroundColor] = style.theme.color(for: .deleted) }
            out.append(NSAttributedString(string: trimmed(text) + "\n", attributes: a))
        case let .text(text):
            out.append(label(count.map { "Out [\($0)]" } ?? "Out", style: style, colour: style.theme.muted))
            out.append(NSAttributedString(string: trimmed(text) + "\n", attributes: a))
        case let .image(data, _):
            guard let image = PreviewImage.load(data) else { return }
            let attachment = NSTextAttachment()
            attachment.image = image
            let scale = min(1, 560 / image.size.width)
            attachment.bounds = CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale)
            let m = NSMutableAttributedString(attachment: attachment)
            m.append(NSAttributedString(string: "\n"))
            m.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: m.length))
            out.append(m)
        case let .error(name, value, traceback):
            a[.foregroundColor] = style.theme.color(for: .deleted)
            let body = traceback.isEmpty ? "\(name): \(value)" : traceback
            out.append(NSAttributedString(string: trimmed(body) + "\n", attributes: a))
        case let .omitted(description):
            a[.foregroundColor] = style.theme.muted
            a[.font] = Fonts.reading(size: style.readingSize - 2, italic: true)
            out.append(NSAttributedString(string: description + "\n", attributes: a))
        }
    }

    static func trimmed(_ text: String) -> String {
        var t = text
        while t.hasSuffix("\n") { t.removeLast() }
        // Very long outputs are cut.
        if t.utf16.count > 20_000 { t = String(t.prefix(20_000)) + "\n…" }
        return t
    }
}
