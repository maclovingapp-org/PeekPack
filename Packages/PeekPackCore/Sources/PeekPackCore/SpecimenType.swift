import Foundation

/// A kind of file PeekPack can preview. Each one can be turned on and off in the app,
/// and each belongs to exactly one Quick Look extension (its `family`).
public enum SpecimenType: String, CaseIterable, Codable, Sendable, Identifiable {
    case sourceCode
    case markdown
    case json
    case yaml
    case toml
    case xml
    case propertyList
    case csv
    case tsv
    case archive
    case subtitles
    case log
    case notebook

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sourceCode: "Source code"
        case .markdown: "Markdown"
        case .json: "JSON"
        case .yaml: "YAML"
        case .toml: "TOML"
        case .xml: "XML"
        case .propertyList: "Property list"
        case .csv: "CSV"
        case .tsv: "TSV"
        case .archive: "Archives"
        case .subtitles: "Subtitles"
        case .log: "Logs"
        case .notebook: "Jupyter notebooks"
        }
    }

    /// The file name extensions shown on the type's card (not every extension PeekPack reads).
    public var sampleExtensions: [String] {
        switch self {
        case .sourceCode: ["swift", "py", "js", "ts", "go", "rs", "c", "java", "rb", "sh"]
        case .markdown: ["md", "markdown"]
        case .json: ["json", "jsonl", "geojson"]
        case .yaml: ["yaml", "yml"]
        case .toml: ["toml"]
        case .xml: ["xml", "svg", "xsd"]
        case .propertyList: ["plist"]
        case .csv: ["csv"]
        case .tsv: ["tsv", "tab"]
        case .archive: ["zip", "tar", "gz", "bz2", "xz", "7z", "rar"]
        case .subtitles: ["srt", "vtt"]
        case .log: ["log"]
        case .notebook: ["ipynb"]
        }
    }

    public var family: PreviewFamily {
        switch self {
        case .sourceCode: .code
        case .markdown: .markdown
        case .json, .yaml, .toml, .xml, .propertyList: .data
        case .csv, .tsv: .table
        case .archive: .archive
        case .subtitles, .log, .notebook: .text
        }
    }

    /// Whether Finder thumbnails are drawn for this type.
    public var hasThumbnail: Bool {
        switch self {
        case .archive: false
        default: true
        }
    }
}

/// One Quick Look preview extension inside PeekPack.app. Families never share a content type.
public enum PreviewFamily: String, CaseIterable, Codable, Sendable, Identifiable {
    case code, markdown, data, table, archive, text

    public var id: String { rawValue }

    public var extensionName: String {
        switch self {
        case .code: "PeekPack Code"
        case .markdown: "PeekPack Markdown"
        case .data: "PeekPack Data"
        case .table: "PeekPack Tables"
        case .archive: "PeekPack Archives"
        case .text: "PeekPack Text"
        }
    }

    /// Bundle identifier of the extension, `com.macloving.peekpack.<Name>`.
    public var bundleIdentifier: String {
        switch self {
        case .code: "com.macloving.peekpack.PreviewCode"
        case .markdown: "com.macloving.peekpack.PreviewMarkdown"
        case .data: "com.macloving.peekpack.PreviewData"
        case .table: "com.macloving.peekpack.PreviewTables"
        case .archive: "com.macloving.peekpack.PreviewArchives"
        case .text: "com.macloving.peekpack.PreviewText"
        }
    }

    public var types: [SpecimenType] { SpecimenType.allCases.filter { $0.family == self } }
}

public enum PeekPackIdentity {
    public static let appGroup = "YOURTEAMID.com.macloving.peekpack"
    public static let thumbnailExtension = "com.macloving.peekpack.Thumbnails"
}
