import Foundation

/// A colour theme for previews. Each theme has a light and a dark version and follows the system.
public enum ThemeID: String, CaseIterable, Codable, Sendable, Identifiable {
    case specimen, newsprint, blueprint, garden, ink
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .specimen: "Specimen"
        case .newsprint: "Newsprint"
        case .blueprint: "Blueprint"
        case .garden: "Garden"
        case .ink: "Ink"
        }
    }

    public var blurb: String {
        switch self {
        case .specimen: "Cream paper, black ink, red for words the language owns."
        case .newsprint: "Grey paper with warm browns. Calm for long files."
        case .blueprint: "Blue ground in the dark, pale blue paper in the light."
        case .garden: "Greens and ochres on warm white."
        case .ink: "No colour at all: weight and italics only."
        }
    }
}

/// The monospaced font previews use for code and raw text.
public enum CodeFont: String, CaseIterable, Codable, Sendable, Identifiable {
    case redHatMono, sfMono, menlo, courier
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .redHatMono: "Red Hat Mono"
        case .sfMono: "SF Mono"
        case .menlo: "Menlo"
        case .courier: "Courier New"
        }
    }
}

/// What PeekPack's app and extensions share through the App Group. Saved as one versioned JSON
/// value so a half-written setting can't exist.
public struct PeekSettings: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version = PeekSettings.currentVersion
    public var theme: ThemeID = .specimen
    public var codeFont: CodeFont = .redHatMono
    public var fontSize: Double = 12
    public var wrapLines = false
    public var showLineNumbers = true
    public var disabledTypes: Set<SpecimenType> = []
    /// Markdown opens rendered; this opens it as source instead.
    public var markdownOpensAsSource = false
    /// Data files open as a tree; this opens them as text instead.
    public var dataOpensAsText = false

    public init() {}

    public func isEnabled(_ type: SpecimenType) -> Bool { !disabledTypes.contains(type) }

    public static let fontSizes: ClosedRange<Double> = 9...24

    enum CodingKeys: String, CodingKey {
        case version, theme, codeFont, fontSize, wrapLines, showLineNumbers, disabledTypes, markdownOpensAsSource, dataOpensAsText
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        theme = (try? c.decodeIfPresent(ThemeID.self, forKey: .theme)) ?? .specimen
        codeFont = (try? c.decodeIfPresent(CodeFont.self, forKey: .codeFont)) ?? .redHatMono
        fontSize = min(max((try? c.decodeIfPresent(Double.self, forKey: .fontSize)) ?? 12, Self.fontSizes.lowerBound), Self.fontSizes.upperBound)
        wrapLines = (try? c.decodeIfPresent(Bool.self, forKey: .wrapLines)) ?? false
        showLineNumbers = (try? c.decodeIfPresent(Bool.self, forKey: .showLineNumbers)) ?? true
        // Unknown type names from a newer version are skipped, not fatal.
        let names = (try? c.decodeIfPresent([String].self, forKey: .disabledTypes)) ?? []
        disabledTypes = Set(names.compactMap(SpecimenType.init(rawValue:)))
        markdownOpensAsSource = (try? c.decodeIfPresent(Bool.self, forKey: .markdownOpensAsSource)) ?? false
        dataOpensAsText = (try? c.decodeIfPresent(Bool.self, forKey: .dataOpensAsText)) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(version, forKey: .version)
        try c.encode(theme, forKey: .theme)
        try c.encode(codeFont, forKey: .codeFont)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(wrapLines, forKey: .wrapLines)
        try c.encode(showLineNumbers, forKey: .showLineNumbers)
        try c.encode(disabledTypes.map(\.rawValue).sorted(), forKey: .disabledTypes)
        try c.encode(markdownOpensAsSource, forKey: .markdownOpensAsSource)
        try c.encode(dataOpensAsText, forKey: .dataOpensAsText)
    }
}

/// Reads and writes the shared settings in the App Group's defaults.
public struct SettingsStore: Sendable {
    public static let key = "PeekPackSettings"
    let suiteName: String?

    public init(suiteName: String? = PeekPackIdentity.appGroup) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults { suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard }

    public enum LoadResult: Sendable, Equatable {
        case loaded(PeekSettings)
        case defaults
        /// Written by a newer PeekPack: used read-only, never overwritten by this version.
        case newer(PeekSettings)
        /// Couldn't be read: set aside and replaced by the defaults.
        case damaged
    }

    public func loadResult() -> LoadResult {
        guard let data = defaults.data(forKey: Self.key) else { return .defaults }
        guard let settings = try? JSONDecoder().decode(PeekSettings.self, from: data) else {
            defaults.set(data, forKey: Self.key + ".damaged")
            return .damaged
        }
        return settings.version > PeekSettings.currentVersion ? .newer(settings) : .loaded(settings)
    }

    public func load() -> PeekSettings {
        switch loadResult() {
        case let .loaded(s), let .newer(s): s
        case .defaults, .damaged: PeekSettings()
        }
    }

    /// Saves unless the stored settings come from a newer version.
    @discardableResult
    public func save(_ settings: PeekSettings) -> Bool {
        if case .newer = loadResult() { return false }
        guard let data = try? JSONEncoder().encode(settings) else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }
}
