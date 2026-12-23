import AppKit

/// Colours and weights for previews. Every theme has a light and a dark version that follow the
/// system appearance; every token colour reaches 4.5:1 against its paper (checked by tests and
/// recorded in docs/design-system.md).
public struct SyntaxTheme: Sendable {
    public struct Palette: Sendable {
        var paper: UInt32
        var ink: UInt32
        var muted: UInt32
        var rule: UInt32
        var keyword: UInt32
        var type: UInt32
        var string: UInt32
        var number: UInt32
        var attribute: UInt32
        var accent: UInt32
        var inserted: UInt32
        var deleted: UInt32
        var well: UInt32
    }

    public let id: ThemeID
    let light: Palette
    let dark: Palette
    /// Keywords set in medium weight (Ink uses weight instead of colour).
    let boldKeywords: Bool

    public static func named(_ id: ThemeID) -> SyntaxTheme {
        switch id {
        case .specimen: specimen
        case .newsprint: newsprint
        case .blueprint: blueprint
        case .garden: garden
        case .ink: ink
        }
    }

    static let specimen = SyntaxTheme(
        id: .specimen,
        light: Palette(paper: 0xFBF8F1, ink: 0x1A1916, muted: 0x6A6458, rule: 0xE3DBC9, keyword: 0xB02A16, type: 0x1E4C78,
                       string: 0x3A6526, number: 0x8A4B00, attribute: 0x7E3474, accent: 0xB02A16, inserted: 0x2F6A2F, deleted: 0xB02A16, well: 0xF2ECDF),
        dark: Palette(paper: 0x1A1915, ink: 0xEEE8DA, muted: 0x9A9282, rule: 0x34302A, keyword: 0xF2735A, type: 0x8DB8E8,
                      string: 0xA8CC8C, number: 0xE3B66B, attribute: 0xD69FD2, accent: 0xF2735A, inserted: 0x9FD39F, deleted: 0xF2735A, well: 0x23211C),
        boldKeywords: false
    )

    static let newsprint = SyntaxTheme(
        id: .newsprint,
        light: Palette(paper: 0xEEECE7, ink: 0x24221E, muted: 0x66625A, rule: 0xD6D2C8, keyword: 0x7A3B14, type: 0x3F4F5C,
                       string: 0x5A5A1E, number: 0x8A3A2A, attribute: 0x5E4A78, accent: 0x7A3B14, inserted: 0x3F6332, deleted: 0x8A3A2A, well: 0xE3E0D8),
        dark: Palette(paper: 0x22211F, ink: 0xE4E0D6, muted: 0x9C978C, rule: 0x3A3833, keyword: 0xE0A27A, type: 0xA9BCCB,
                      string: 0xCACB8A, number: 0xE59A88, attribute: 0xC0ADDC, accent: 0xE0A27A, inserted: 0xA9CF98, deleted: 0xE59A88, well: 0x2A2926),
        boldKeywords: false
    )

    static let blueprint = SyntaxTheme(
        id: .blueprint,
        light: Palette(paper: 0xF0F4F8, ink: 0x14263C, muted: 0x58677A, rule: 0xD3DDE8, keyword: 0x0B4F9E, type: 0x6B3FA0,
                       string: 0x1F6A5A, number: 0xA0420F, attribute: 0x8A2F6E, accent: 0x0B4F9E, inserted: 0x1F6A5A, deleted: 0xA8321D, well: 0xE3EAF2),
        dark: Palette(paper: 0x10213A, ink: 0xE6EEF8, muted: 0x9DB0C8, rule: 0x24395A, keyword: 0x8CC4FF, type: 0xC8B2F5,
                      string: 0x8FE0C8, number: 0xFFB98A, attribute: 0xF2A6D8, accent: 0x8CC4FF, inserted: 0x8FE0C8, deleted: 0xFF9C87, well: 0x172A47),
        boldKeywords: false
    )

    static let garden = SyntaxTheme(
        id: .garden,
        light: Palette(paper: 0xF8F6EE, ink: 0x1E2419, muted: 0x626A58, rule: 0xDDE0CF, keyword: 0x2E6A1F, type: 0x7A5A0A,
                       string: 0x9A4513, number: 0x2F5A80, attribute: 0x7A3F6A, accent: 0x2E6A1F, inserted: 0x2E6A1F, deleted: 0xA8321D, well: 0xEEEDE0),
        dark: Palette(paper: 0x17201A, ink: 0xE5EBDD, muted: 0x9AA690, rule: 0x2D3A2F, keyword: 0x9CD67F, type: 0xE6C66E,
                      string: 0xF0A877, number: 0x92C3EC, attribute: 0xDDA6D0, accent: 0x9CD67F, inserted: 0x9CD67F, deleted: 0xFF9C87, well: 0x1E2921),
        boldKeywords: false
    )

    static let ink = SyntaxTheme(
        id: .ink,
        light: Palette(paper: 0xFFFFFF, ink: 0x111111, muted: 0x5E5E5E, rule: 0xE2E2E2, keyword: 0x111111, type: 0x111111,
                       string: 0x3A3A3A, number: 0x111111, attribute: 0x3A3A3A, accent: 0x111111, inserted: 0x111111, deleted: 0x5E5E5E, well: 0xF2F2F2),
        dark: Palette(paper: 0x121212, ink: 0xF0F0F0, muted: 0xA3A3A3, rule: 0x2E2E2E, keyword: 0xF0F0F0, type: 0xF0F0F0,
                      string: 0xD0D0D0, number: 0xF0F0F0, attribute: 0xD0D0D0, accent: 0xF0F0F0, inserted: 0xF0F0F0, deleted: 0xA3A3A3, well: 0x1D1D1D),
        boldKeywords: true
    )

    // MARK: Resolved colours

    private func dynamic(_ pick: @escaping @Sendable (Palette) -> UInt32) -> NSColor {
        let light = self.light, dark = self.dark
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: pick(isDark ? dark : light))
        }
    }

    public var paper: NSColor { dynamic(\.paper) }
    public var ink: NSColor { dynamic(\.ink) }
    public var muted: NSColor { dynamic(\.muted) }
    public var rule: NSColor { dynamic(\.rule) }
    public var accent: NSColor { dynamic(\.accent) }
    public var well: NSColor { dynamic(\.well) }
    public var link: NSColor { dynamic(\.type) }

    public func color(for kind: TokenKind) -> NSColor? {
        switch kind {
        case .plain, .emphasis: nil
        case .keyword, .heading, .tag: dynamic(\.keyword)
        case .type, .attributeName, .link: dynamic(\.type)
        case .string: dynamic(\.string)
        case .number, .constant, .variable: dynamic(\.number)
        case .comment, .meta: dynamic(\.muted)
        case .function: nil
        case .attribute, .preprocessor: dynamic(\.attribute)
        case .inserted: dynamic(\.inserted)
        case .deleted: dynamic(\.deleted)
        }
    }

    /// Light and dark values for a token, for the contrast table and tests.
    public func hexes(for kind: TokenKind) -> (light: UInt32, dark: UInt32) {
        let pick: (Palette) -> UInt32 = { p in
            switch kind {
            case .plain, .emphasis, .function: p.ink
            case .keyword, .heading, .tag: p.keyword
            case .type, .attributeName, .link: p.type
            case .string: p.string
            case .number, .constant, .variable: p.number
            case .comment, .meta: p.muted
            case .attribute, .preprocessor: p.attribute
            case .inserted: p.inserted
            case .deleted: p.deleted
            }
        }
        return (pick(light), pick(dark))
    }

    public var paperHexes: (light: UInt32, dark: UInt32) { (light.paper, dark.paper) }
    public var wellHexes: (light: UInt32, dark: UInt32) { (light.well, dark.well) }

    /// Which tokens get a different weight or slant.
    public enum Style { case regular, medium, bold, italic }

    public func style(for kind: TokenKind) -> Style {
        switch kind {
        case .comment: .italic
        case .heading: .bold
        case .keyword: boldKeywords ? .bold : .regular
        case .function: .medium
        case .emphasis: .italic
        case .type: boldKeywords ? .medium : .regular
        default: .regular
        }
    }
}

/// WCAG relative-luminance contrast between two sRGB colours.
public enum Contrast {
    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ v: UInt32) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel((hex >> 16) & 0xFF) + 0.7152 * channel((hex >> 8) & 0xFF) + 0.0722 * channel(hex & 0xFF)
    }
}
