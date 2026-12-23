import AppKit
import CoreText

/// Registers the bundled Red Hat faces for this process (the app and each extension are separate
/// processes, so each registers its own).
public enum Fonts {
    private static let once: Bool = {
        let bundle = Bundle(for: BundleToken.self)
        let urls = (bundle.urls(forResourcesWithExtension: "otf", subdirectory: "Fonts") ?? [])
            + (bundle.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [])
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return !urls.isEmpty
    }()

    @discardableResult
    public static func registerIfNeeded() -> Bool { once }

    /// The monospaced font for previews, from the settings.
    public static func code(_ choice: CodeFont, size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        registerIfNeeded()
        switch choice {
        case .redHatMono:
            let name = italic ? "RedHatMono-Italic" : weight >= .bold ? "RedHatMono-Bold" : weight >= .medium ? "RedHatMono-Medium" : "RedHatMono-Regular"
            return NSFont(name: name, size: size) ?? .monospacedSystemFont(ofSize: size, weight: weight)
        case .sfMono:
            let font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
            return italic ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
        case .menlo:
            let base = NSFont(name: weight >= .bold ? "Menlo-Bold" : italic ? "Menlo-Italic" : "Menlo-Regular", size: size)
            return base ?? .monospacedSystemFont(ofSize: size, weight: weight)
        case .courier:
            let base = NSFont(name: weight >= .bold ? "CourierNewPS-BoldMT" : italic ? "CourierNewPS-ItalicMT" : "CourierNewPSMT", size: size)
            return base ?? .monospacedSystemFont(ofSize: size, weight: weight)
        }
    }

    /// Reading text in previews (Markdown, notebooks, subtitles).
    public static func reading(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        registerIfNeeded()
        let name: String
        switch (weight, italic) {
        case (_, true): name = "RedHatText-Italic"
        case let (w, _) where w >= .bold: name = "RedHatText-Bold"
        case let (w, _) where w >= .medium: name = "RedHatText-Medium"
        default: name = "RedHatText-Regular"
        }
        return NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }

    public static func display(size: CGFloat, weight: NSFont.Weight = .bold) -> NSFont {
        registerIfNeeded()
        let name = weight >= .black ? "RedHatDisplay-Black" : weight >= .bold ? "RedHatDisplay-Bold" : "RedHatDisplay-Medium"
        return NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }
}

final class BundleToken {}
