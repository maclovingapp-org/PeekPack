import AppKit

/// Everything a renderer needs to know about how the person wants previews set.
public struct RenderStyle: Sendable {
    public var settings: PeekSettings
    public var theme: SyntaxTheme

    public init(settings: PeekSettings) {
        self.settings = settings
        self.theme = SyntaxTheme.named(settings.theme)
    }

    public var codeSize: CGFloat { CGFloat(settings.fontSize) }
    /// Reading text is set a little larger than code.
    public var readingSize: CGFloat { CGFloat(settings.fontSize) + 2 }

    public func codeFont(_ style: SyntaxTheme.Style = .regular) -> NSFont {
        switch style {
        case .regular: Fonts.code(settings.codeFont, size: codeSize)
        case .medium: Fonts.code(settings.codeFont, size: codeSize, weight: .medium)
        case .bold: Fonts.code(settings.codeFont, size: codeSize, weight: .bold)
        case .italic: Fonts.code(settings.codeFont, size: codeSize, italic: true)
        }
    }

    public var codeParagraph: NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.18
        p.lineBreakMode = settings.wrapLines ? .byWordWrapping : .byClipping
        // Wrapped lines hang under the first character, not the margin.
        let space = (" " as NSString).size(withAttributes: [.font: codeFont()]).width
        p.defaultTabInterval = space * 4
        p.tabStops = []
        return p
    }
}

public enum CodeRenderer {
    /// Source text with its tokens coloured.
    public static func attributed(_ text: String, tokens: [Token], style: RenderStyle) -> NSAttributedString {
        let theme = style.theme
        let base: [NSAttributedString.Key: Any] = [
            .font: style.codeFont(),
            .foregroundColor: theme.ink,
            .paragraphStyle: style.codeParagraph,
            .ligature: 0,
        ]
        let result = NSMutableAttributedString(string: text, attributes: base)
        let length = result.length
        // One colour and font object per kind, shared by every run.
        var colours: [TokenKind: NSColor] = [:]
        var fonts: [TokenKind: NSFont] = [:]
        for kind in TokenKind.allCases {
            colours[kind] = theme.color(for: kind)
            let s = theme.style(for: kind)
            if s != .regular { fonts[kind] = style.codeFont(s) }
        }
        result.beginEditing()
        for token in tokens where token.location + token.length <= length {
            let range = token.range
            if let colour = colours[token.kind] { result.addAttribute(.foregroundColor, value: colour, range: range) }
            if let font = fonts[token.kind] { result.addAttribute(.font, value: font, range: range) }
            if token.kind == .link { result.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range) }
        }
        result.endEditing()
        return result
    }

    /// Highlights a language's text in one go.
    public static func attributed(_ text: String, language: Language, style: RenderStyle) -> NSAttributedString {
        attributed(text, tokens: Highlighter.tokens(for: text, language: language), style: style)
    }
}
