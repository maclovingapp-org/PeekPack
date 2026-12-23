import Foundation

/// Decides how a file is previewed, from its name (and, when that says nothing, its first line).
public enum Detection {
    private static let byExtension: [String: SpecimenType] = {
        var map: [String: SpecimenType] = [:]
        let table: [(SpecimenType, [String])] = [
            (.markdown, ["md", "markdown", "mdown", "mkd", "mkdn", "mdx", "rmd", "rmarkdown", "mdtext", "mdtxt"]),
            (.json, ["json", "jsonc", "json5", "jsonl", "ndjson", "geojson", "topojson", "webmanifest", "har", "jsonld", "avsc"]),
            (.yaml, ["yaml", "yml"]),
            (.toml, ["toml"]),
            (.xml, ["xml", "svg", "xsd", "xsl", "xslt", "rss", "atom", "xib", "storyboard", "csproj", "fsproj", "vbproj", "props", "targets", "resx", "wsdl", "xaml", "kml", "gpx", "opml", "dae", "xcscheme", "sdef", "xliff", "xlf", "tmx"]),
            (.propertyList, ["plist", "entitlements", "strings.plist", "stringsdict", "xcprivacy"]),
            (.csv, ["csv"]),
            (.tsv, ["tsv", "tab", "psv"]),
            (.archive, ["zip", "tar", "tgz", "tbz", "tbz2", "txz", "gz", "bz2", "xz", "lzma", "7z", "rar", "cpio", "xar", "jar", "war", "ear", "apk", "ipa", "cbz", "cbr", "zst", "lz4", "iso"]),
            (.subtitles, ["srt", "vtt", "webvtt", "sbv"]),
            (.log, ["log", "out", "err"]),
            (.notebook, ["ipynb"]),
        ]
        for (type, exts) in table { for ext in exts { map[ext] = type } }
        return map
    }()

    /// The specimen type for a file name, or nil if PeekPack doesn't preview it.
    public static func type(forFileName fileName: String) -> SpecimenType? {
        let lower = fileName.lowercased()
        // Compound extensions.
        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tar.xz") || lower.hasSuffix(".tar.zst") { return .archive }
        let ext = (lower as NSString).pathExtension
        if let type = byExtension[ext] { return type }
        if Language.forFile(named: fileName) != nil { return .sourceCode }
        if lower.hasPrefix("readme") || lower.hasPrefix("changelog") || lower == "license" || lower == "authors" { return .sourceCode }
        return nil
    }

    /// The language used to colour a file as source code, or plain text when none matches.
    public static func language(forFileName fileName: String, firstLine: Substring? = nil) -> Language {
        if let language = Language.forFile(named: fileName) { return language }
        if let firstLine, let language = Language.forShebang(firstLine) { return language }
        return Language.plain
    }

    /// The language used for a type's text view (the raw view of data files and so on).
    public static func language(for type: SpecimenType, fileName: String) -> Language {
        switch type {
        case .json, .notebook: Language.named("json")!
        case .yaml: Language.named("yaml")!
        case .toml: Language.named("toml")!
        case .xml, .propertyList: Language.named("xml")!
        case .markdown: Language.named("markdown")!
        case .csv, .tsv, .subtitles, .log, .archive: Language.plain
        case .sourceCode: language(forFileName: fileName)
        }
    }
}
