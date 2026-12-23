import AppKit
import SwiftUI

/// PeekPack's design tokens: colours by role, type, spacing, radii and motion.
/// Views use these names only, never literal values. See docs/design-system.md.
public enum PP {}

// MARK: - Colour

extension PP {
    /// A colour with light, dark and Increase Contrast versions, resolved by the view's appearance.
    struct Swatch: Sendable {
        let light: UInt32
        let dark: UInt32
        let lightHigh: UInt32?
        let darkHigh: UInt32?

        init(_ light: UInt32, _ dark: UInt32, high lightHigh: UInt32? = nil, _ darkHigh: UInt32? = nil) {
            self.light = light
            self.dark = dark
            self.lightHigh = lightHigh
            self.darkHigh = darkHigh
        }

        var nsColor: NSColor {
            let swatch = self
            return NSColor(name: nil) { appearance in
                let match = appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua])
                switch match {
                case .darkAqua?: return NSColor(hex: swatch.dark)
                case .accessibilityHighContrastAqua?: return NSColor(hex: swatch.lightHigh ?? swatch.light)
                case .accessibilityHighContrastDarkAqua?: return NSColor(hex: swatch.darkHigh ?? swatch.dark)
                default: return NSColor(hex: swatch.light)
                }
            }
        }
    }

    /// Colour roles. The values come from the app icon: cream stock, black ink, one red.
    public enum Ink {
        // Surfaces
        /// The window: uncoated cream stock.
        public static let stock = Swatch(0xF2ECDF, 0x161511, high: 0xF7F3EA, 0x0E0D0A).nsColor
        /// A specimen card, a little brighter than the stock.
        public static let card = Swatch(0xFBF8F1, 0x201E19, high: 0xFFFFFF, 0x1A1814).nsColor
        /// A sunken well: the proof area, code blocks inside a card.
        public static let well = Swatch(0xEAE3D3, 0x0F0E0B, high: 0xE6DECB, 0x000000).nsColor
        /// The paper of a preview.
        public static let paper = Swatch(0xFBF8F1, 0x1A1915, high: 0xFFFFFF, 0x000000).nsColor

        // Text
        /// Body text and titles.
        public static let primary = Swatch(0x1A1916, 0xEEE8DA, high: 0x000000, 0xFFFFFF).nsColor
        /// Captions, facts, line numbers.
        public static let secondary = Swatch(0x5C574D, 0xA8A090, high: 0x3A362F, 0xD3CCBC).nsColor
        /// The one accent: active tab, the PeekPack wordmark, a type that is off.
        public static let red = Swatch(0xB8301B, 0xF2735A, high: 0x8E2212, 0xFF9C87).nsColor
        /// Text on a red fill.
        public static let onRed = Swatch(0xFFFFFF, 0x1A1916, high: 0xFFFFFF, 0x000000).nsColor

        // Lines
        /// Hairlines between rows and around cards (decorative, not a control boundary).
        public static let rule = Swatch(0xD9D0BD, 0x3A362D, high: 0x8A8170, 0x8A8270).nsColor
        /// Borders of controls and the focus ring: 3:1 against every surface.
        public static let control = Swatch(0x7A7364, 0x8C8473, high: 0x3A362F, 0xC9C1B0).nsColor
        /// Selected row in a table or tree.
        public static let selection = Swatch(0xF1D8CF, 0x4A2A22, high: 0xE7BFB1, 0x6A3426).nsColor
        /// Row striping in tables.
        public static let stripe = Swatch(0xF5F0E5, 0x1F1D18, high: 0xF0E9DA, 0x141310).nsColor

        /// Raw values for the contrast table (docs/design-system.md) and its tests.
        static let surfaces: [(String, Swatch)] = [
            ("stock", Swatch(0xF2ECDF, 0x161511, high: 0xF7F3EA, 0x0E0D0A)),
            ("card", Swatch(0xFBF8F1, 0x201E19, high: 0xFFFFFF, 0x1A1814)),
            ("well", Swatch(0xEAE3D3, 0x0F0E0B, high: 0xE6DECB, 0x000000)),
        ]
        static let texts: [(String, Swatch)] = [
            ("primary", Swatch(0x1A1916, 0xEEE8DA, high: 0x000000, 0xFFFFFF)),
            ("secondary", Swatch(0x5C574D, 0xA8A090, high: 0x3A362F, 0xD3CCBC)),
            ("red", Swatch(0xB8301B, 0xF2735A, high: 0x8E2212, 0xFF9C87)),
        ]
        static let controls: [(String, Swatch)] = [
            ("control", Swatch(0x7A7364, 0x8C8473, high: 0x3A362F, 0xC9C1B0)),
            ("red", Swatch(0xB8301B, 0xF2735A, high: 0x8E2212, 0xFF9C87)),
        ]
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

public extension Color {
    static let ppStock = Color(nsColor: PP.Ink.stock)
    static let ppCard = Color(nsColor: PP.Ink.card)
    static let ppWell = Color(nsColor: PP.Ink.well)
    static let ppPaper = Color(nsColor: PP.Ink.paper)
    static let ppPrimary = Color(nsColor: PP.Ink.primary)
    static let ppSecondary = Color(nsColor: PP.Ink.secondary)
    static let ppRed = Color(nsColor: PP.Ink.red)
    static let ppOnRed = Color(nsColor: PP.Ink.onRed)
    static let ppRule = Color(nsColor: PP.Ink.rule)
    static let ppControl = Color(nsColor: PP.Ink.control)
    static let ppSelection = Color(nsColor: PP.Ink.selection)
    static let ppStripe = Color(nsColor: PP.Ink.stripe)
}

// MARK: - Type

extension PP {
    /// The bundled faces (SIL Open Font License): Red Hat Display for titles, Red Hat Text for
    /// everything else, Red Hat Mono for code and figures.
    public enum Face: String, Sendable {
        case displayMedium = "RedHatDisplay-Medium"
        case displayBold = "RedHatDisplay-Bold"
        case displayBlack = "RedHatDisplay-Black"
        case text = "RedHatText-Regular"
        case textItalic = "RedHatText-Italic"
        case textMedium = "RedHatText-Medium"
        case textBold = "RedHatText-Bold"
        case mono = "RedHatMono-Regular"
        case monoItalic = "RedHatMono-Italic"
        case monoMedium = "RedHatMono-Medium"
        case monoBold = "RedHatMono-Bold"

        public func nsFont(_ size: CGFloat) -> NSFont {
            Fonts.registerIfNeeded()
            return NSFont(name: rawValue, size: size) ?? .systemFont(ofSize: size)
        }

        /// A SwiftUI font that scales with the text style it is relative to.
        public func font(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
            Fonts.registerIfNeeded()
            return .custom(rawValue, size: size, relativeTo: style)
        }
    }

    /// The type scale. Sizes are points at the default text size.
    public enum TypeScale {
        /// The masthead: "PeekPack".
        public static let masthead: (Face, CGFloat) = (.displayBlack, 30)
        /// A section title: "Specimens".
        public static let title: (Face, CGFloat) = (.displayBold, 22)
        /// A card title: "Source code".
        public static let cardTitle: (Face, CGFloat) = (.displayBold, 16)
        /// Body text and controls.
        public static let body: (Face, CGFloat) = (.text, 13)
        public static let bodyMedium: (Face, CGFloat) = (.textMedium, 13)
        /// Captions and facts.
        public static let caption: (Face, CGFloat) = (.text, 11)
        /// Small capitals-style labels ("NO. 01"), set in mono with tracking.
        public static let label: (Face, CGFloat) = (.monoMedium, 10)
        /// Code inside the app's own surfaces.
        public static let code: (Face, CGFloat) = (.mono, 11)
    }
}

public extension Font {
    static func pp(_ token: (PP.Face, CGFloat), relativeTo style: Font.TextStyle = .body) -> Font {
        token.0.font(token.1, relativeTo: style)
    }
}

// MARK: - Space, shape, motion

extension PP {
    /// An 4-point grid. Layout uses these steps only.
    public enum Space {
        public static let hair: CGFloat = 1
        public static let xxs: CGFloat = 2
        public static let xs: CGFloat = 4
        public static let s: CGFloat = 8
        public static let m: CGFloat = 12
        public static let l: CGFloat = 16
        public static let xl: CGFloat = 24
        public static let xxl: CGFloat = 32
        public static let page: CGFloat = 40
    }

    public enum Radius {
        /// Cards and wells: barely rounded, like trimmed stock.
        public static let card: CGFloat = 3
        /// Buttons and switches.
        public static let control: CGFloat = 2
    }

    public enum Stroke {
        public static let hairline: CGFloat = 1
        /// Control borders and glyphs.
        public static let ink: CGFloat = 1.5
        /// The focus ring and the active tab underline.
        public static let focus: CGFloat = 2
    }

    public enum Motion {
        /// Tab and toggle changes. Reduce Motion turns every animation into none.
        public static let quick: Double = 0.14
        public static let settle: Double = 0.22

        @MainActor public static func animation(_ duration: Double = quick) -> Animation? {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: duration)
        }
    }

    public enum Layout {
        public static let minWindowWidth: CGFloat = 760
        public static let minWindowHeight: CGFloat = 520
        public static let cardMinWidth: CGFloat = 264
        public static let cardSampleHeight: CGFloat = 132
    }
}
