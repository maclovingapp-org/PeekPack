import AppKit

/// What a preview shows for one file, prepared off the main thread. Several views ("modes") of
/// the same file can exist, such as Rendered and Source, or Tree and Text.
public final class PreviewModel: @unchecked Sendable {
    public enum Body {
        /// Monospaced text with line numbers (code, logs, raw data).
        case code(NSAttributedString, lineCount: Int)
        /// Reading text laid out with TextKit 1 (Markdown, notebooks, subtitles).
        case rich(NSAttributedString)
        case tree(DataNode)
        case table(CSVTable)
        case archive(ArchiveListing, [ArchiveFolder])
        /// Nothing to show but an explanation.
        case message(title: String, detail: String)
    }

    public struct Mode {
        public let title: String
        public let body: Body
    }

    public let url: URL
    public let type: SpecimenType?
    public let modes: [Mode]
    public let initialMode: Int
    /// Short facts for the header: "Swift", "412 lines", "UTF-8", "12 KB".
    public let facts: [String]
    /// A notice under the header: a cut-off file or a parse error.
    public let notice: String?
    public let noticeIsProblem: Bool
    /// The type is turned off in PeekPack: Quick Look should fall back to macOS's own preview.
    public let isDisabled: Bool
    public let style: RenderStyle

    init(url: URL, type: SpecimenType?, modes: [Mode], initialMode: Int = 0, facts: [String], notice: String? = nil,
         noticeIsProblem: Bool = false, isDisabled: Bool = false, style: RenderStyle) {
        self.url = url
        self.type = type
        self.modes = modes
        self.initialMode = min(initialMode, max(modes.count - 1, 0))
        self.facts = facts
        self.notice = notice
        self.noticeIsProblem = noticeIsProblem
        self.isDisabled = isDisabled
        self.style = style
    }

    public var fileName: String { url.lastPathComponent }
}

/// Reads a file and prepares its preview. Never throws: anything that can't be parsed comes
/// back as plain text or a message, so Quick Look never shows a blank panel.
public enum PreviewLoader {
    /// How much of a text file is read and coloured.
    public static let codeLimit = 2 * 1024 * 1024
    /// Logs are read up to this size; the rest is skipped and the header says so.
    public static let logLimit = 2 * 1024 * 1024
    /// Structured files up to this size get a tree; larger ones show their text only.
    public static let treeLimit = 6 * 1024 * 1024
    public static let notebookLimit = 24 * 1024 * 1024
    /// Subtitles set as a list; the source view has them all.
    public static let cueLimit = 20_000

    public static func load(_ url: URL, settings: PeekSettings, typeOverride: SpecimenType? = nil, ignoreDisabled: Bool = false) -> PreviewModel {
        // Readers and renderers call themselves for each level of nesting in a file.
        ReadingLimits.withLargeStack { prepare(url, settings: settings, typeOverride: typeOverride, ignoreDisabled: ignoreDisabled) }
    }

    private static func prepare(_ url: URL, settings: PeekSettings, typeOverride: SpecimenType?, ignoreDisabled: Bool) -> PreviewModel {
        let style = RenderStyle(settings: settings)
        let name = url.lastPathComponent
        let type = typeOverride ?? Detection.type(forFileName: name)
        if let type, !ignoreDisabled, !settings.isEnabled(type) {
            return PreviewModel(url: url, type: type, modes: [Mode(title: "Off", body: .message(
                title: "\(type.title) previews are off",
                detail: "PeekPack leaves \(type.title) files to macOS. Turn them back on in PeekPack's Specimens."))],
                facts: [type.title], isDisabled: true, style: style)
        }
        switch type {
        case .markdown?: return markdown(url, style: style)
        case .json?, .yaml?, .toml?, .xml?, .propertyList?: return data(url, type: type!, style: style)
        case .csv?, .tsv?: return table(url, type: type!, style: style)
        case .archive?: return archive(url, style: style)
        case .subtitles?: return subtitles(url, style: style)
        case .notebook?: return notebook(url, style: style)
        case .log?: return code(url, type: .log, style: style, limit: logLimit)
        case .sourceCode?, nil: return code(url, type: type ?? .sourceCode, style: style, limit: codeLimit)
        }
    }

    typealias Mode = PreviewModel.Mode

    // MARK: Shared pieces

    static func sizeFact(_ bytes: Int64) -> String { ByteCount.string(bytes) }

    static func lineCount(_ text: String) -> Int {
        var count = 1
        for u in text.utf8 where u == 10 { count += 1 }
        // By byte: "\r\n" is one Character, which isn't "\n".
        if text.utf8.last == 10 { count -= 1 }
        return max(count, text.isEmpty ? 0 : 1)
    }

    static func truncationNotice(_ loaded: LoadedText) -> String? {
        guard loaded.isTruncated else { return nil }
        return "Showing the first \(ByteCount.string(Int64(loaded.bytesRead))) of \(ByteCount.string(loaded.totalBytes))."
    }

    /// The fallback for files that aren't text: a hex dump of the start.
    static func binary(_ url: URL, type: SpecimenType?, style: RenderStyle) -> PreviewModel {
        let (data, total) = (try? TextLoader.readPrefix(url, limit: 4096)) ?? (Data(), 0)
        let dump = TextLoader.hexDump(data)
        let text = CodeRenderer.attributed(dump, tokens: [], style: style)
        return PreviewModel(url: url, type: type, modes: [Mode(title: "Bytes", body: .code(text, lineCount: lineCount(dump)))],
                            facts: ["Not text", sizeFact(total)],
                            notice: "This file isn’t text, though its name says \(type?.title ?? "it is"). These are its first bytes.",
                            noticeIsProblem: true, style: style)
    }

    static func unreadable(_ url: URL, type: SpecimenType?, reason: String, style: RenderStyle) -> PreviewModel {
        PreviewModel(url: url, type: type, modes: [Mode(title: "Error", body: .message(title: "PeekPack can’t read this file", detail: reason))],
                     facts: [type?.title ?? "File"], noticeIsProblem: true, style: style)
    }

    static func loadText(_ url: URL, limit: Int) -> Result<LoadedText, PreviewError> {
        do { return .success(try TextLoader.load(url, limit: limit)) }
        catch let error as PreviewError { return .failure(error) }
        catch { return .failure(.unreadable(error.localizedDescription)) }
    }

    // MARK: Code and logs

    static func code(_ url: URL, type: SpecimenType, style: RenderStyle, limit: Int) -> PreviewModel {
        switch loadText(url, limit: limit) {
        case .failure(.binary): return binary(url, type: type, style: style)
        case .failure(.unreadable(let reason)): return unreadable(url, type: type, reason: reason, style: style)
        case .failure(.empty): return unreadable(url, type: type, reason: "The file is empty.", style: style)
        case .success(let loaded):
            let firstLine = loaded.text.firstLineOfText
            let language = type == .log ? Language.plain : Detection.language(forFileName: url.lastPathComponent, firstLine: firstLine)
            let tokens = type == .log ? LogReader.tokens(for: loaded.text) : Highlighter.tokens(for: loaded.text, language: language)
            let text = CodeRenderer.attributed(loaded.text, tokens: tokens, style: style)
            let lines = lineCount(loaded.text)
            let languageName = type == .log ? "Log" : language.name
            return PreviewModel(url: url, type: type, modes: [Mode(title: "Text", body: .code(text, lineCount: lines))],
                                facts: [languageName, "\(lines.formatted()) \(lines == 1 ? "line" : "lines")", loaded.encoding.rawValue, sizeFact(loaded.totalBytes)],
                                notice: truncationNotice(loaded), style: style)
        }
    }

    // MARK: Markdown

    static func markdown(_ url: URL, style: RenderStyle) -> PreviewModel {
        switch loadText(url, limit: codeLimit) {
        case .failure(.binary): return binary(url, type: .markdown, style: style)
        case .failure(let error): return unreadable(url, type: .markdown, reason: "\(error)", style: style)
        case .success(let loaded) where MarkdownDepth.isTooDeep(loaded.text):
            let source = CodeRenderer.attributed(loaded.text, language: Language.named("markdown")!, style: style)
            let lines = lineCount(loaded.text)
            return PreviewModel(url: url, type: .markdown, modes: [Mode(title: "Source", body: .code(source, lineCount: lines))],
                                facts: ["Markdown", "\(lines.formatted()) lines"],
                                notice: [truncationNotice(loaded), "Its lists or quotes are nested too deeply to set as a page, so this is its source."].compactMap { $0 }.joined(separator: " "),
                                style: style)
        case .success(let loaded):
            let rendered = MarkdownRenderer(style: style, baseURL: url.deletingLastPathComponent()).render(loaded.text)
            let source = CodeRenderer.attributed(loaded.text, language: Language.named("markdown")!, style: style)
            let lines = lineCount(loaded.text)
            var facts = ["Markdown", "\(lines.formatted()) lines"]
            let words = loaded.text.split { $0.isWhitespace }.count
            facts.append("\(words.formatted()) words")
            var notice = truncationNotice(loaded)
            if rendered.remoteImages > 0 {
                let n = rendered.remoteImages
                notice = [notice, "\(n) online \(n == 1 ? "image is" : "images are") not loaded."].compactMap { $0 }.joined(separator: " ")
            }
            return PreviewModel(url: url, type: .markdown,
                                modes: [Mode(title: "Rendered", body: .rich(rendered.text)), Mode(title: "Source", body: .code(source, lineCount: lines))],
                                initialMode: style.settings.markdownOpensAsSource ? 1 : 0, facts: facts, notice: notice, style: style)
        }
    }

    // MARK: Structured data

    static func data(_ url: URL, type: SpecimenType, style: RenderStyle) -> PreviewModel {
        // Binary property lists are read as data, then shown as XML text.
        if type == .propertyList, let head = try? TextLoader.readPrefix(url, limit: 8).0, head.starts(with: Array("bplist".utf8)) {
            let (data, total) = (try? TextLoader.readPrefix(url, limit: treeLimit * 4)) ?? (Data(), 0)
            let facts = ["Property list", "Binary", sizeFact(total)]
            // A binary property list can't be read in part.
            if Int64(data.count) < total {
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Text", body: .message(
                    title: "This property list is too large to preview", detail: "PeekPack reads binary property lists up to \(ByteCount.string(Int64(treeLimit * 4)))."))],
                    facts: facts, style: style)
            }
            do {
                let tree = try PlistReader.parse(data)
                let xml = PlistReader.xmlText(fromBinary: data) ?? ""
                let text = CodeRenderer.attributed(xml, language: Language.named("xml")!, style: style)
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Tree", body: .tree(tree)), Mode(title: "Text", body: .code(text, lineCount: lineCount(xml)))],
                                    initialMode: style.settings.dataOpensAsText ? 1 : 0, facts: facts + ["\(tree.nodeCount.formatted()) values"], style: style)
            } catch let failure as ParseFailure where failure.isLimit {
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Text", body: .message(
                    title: "This property list is too large to preview", detail: failure.message))], facts: facts, style: style)
            } catch {
                return binary(url, type: type, style: style)
            }
        }
        switch loadText(url, limit: treeLimit) {
        case .failure(.binary): return binary(url, type: type, style: style)
        case .failure(let error): return unreadable(url, type: type, reason: "\(error)", style: style)
        case .success(let loaded):
            let language = Detection.language(for: type, fileName: url.lastPathComponent)
            let name = url.lastPathComponent
            var facts = [type.title, loaded.encoding.rawValue, sizeFact(loaded.totalBytes)]
            if loaded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Empty", body: .message(title: "This file is empty", detail: "It has no \(type.title) in it yet."))],
                                    facts: facts, style: style)
            }
            if loaded.isTruncated {
                // Too big for a tree: show the start as text.
                let text = CodeRenderer.attributed(loaded.text, language: language, style: style)
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Text", body: .code(text, lineCount: lineCount(loaded.text)))],
                                    facts: facts, notice: (truncationNotice(loaded) ?? "") + " Files this large are shown as text, not as a tree.", style: style)
            }
            switch DataDocument.parse(loaded.text, type: type, fileName: name) {
            case let .success((tree, format)):
                // Minified JSON is shown tidied in the text view.
                var raw = loaded.text
                if format == .json, lineCount(raw) < 3, raw.utf8.count > 200 { raw = JSONWriter.format(tree, limit: treeLimit * 2) ?? raw }
                let text = CodeRenderer.attributed(raw, language: language, style: style)
                facts.insert("\(tree.nodeCount.formatted()) values", at: 1)
                if format == .jsonLines { facts[0] = "JSON Lines" }
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Tree", body: .tree(tree)), Mode(title: "Text", body: .code(text, lineCount: lineCount(raw)))],
                                    initialMode: style.settings.dataOpensAsText ? 1 : 0, facts: facts, style: style)
            case let .failure(failure):
                let text = NSMutableAttributedString(attributedString: CodeRenderer.attributed(loaded.text, language: language, style: style))
                markErrorLine(failure.line, in: text, style: style)
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Text", body: .code(text, lineCount: lineCount(loaded.text)))],
                                    facts: facts, notice: failure.isLimit ? "Shown as text. " + failure.message : "This \(type.title) has an error. \(failure.description)",
                                    noticeIsProblem: !failure.isLimit, style: style)
            }
        }
    }

    /// Underlines the line a parse error points at.
    static func markErrorLine(_ line: Int?, in text: NSMutableAttributedString, style: RenderStyle) {
        guard let line, line >= 1 else { return }
        let ns = text.string as NSString
        var current = 1
        var location = 0
        while current < line && location < ns.length {
            let r = ns.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(r)
            current += 1
        }
        guard location < ns.length else { return }
        let range = ns.lineRange(for: NSRange(location: location, length: 0))
        text.addAttributes([
            .underlineStyle: NSUnderlineStyle.thick.rawValue | NSUnderlineStyle.patternDot.rawValue,
            .underlineColor: style.theme.color(for: .deleted) ?? style.theme.accent,
        ], range: range)
    }

    // MARK: Tables

    static func table(_ url: URL, type: SpecimenType, style: RenderStyle) -> PreviewModel {
        do {
            let table = try CSVTable(url: url, delimiterHint: type == .tsv ? 9 : nil)
            table.indexMore(rows: 2000)
            var facts = [type == .tsv ? "TSV" : "CSV", "\(table.columnCount) columns", table.delimiterName, table.encoding.rawValue, sizeFact(table.totalBytes)]
            if table.isComplete { facts.insert("\(table.rowCount.formatted()) rows", at: 1) }
            var notes: [String] = []
            if table.isTruncated { notes.append("Very large file: PeekPack shows the first \(CSVTable.maxRows.formatted()) rows.") }
            if table.columnCount > CSVTable.maxColumns { notes.append("PeekPack shows the first \(CSVTable.maxColumns.formatted()) columns.") }
            let notice = notes.isEmpty ? nil : notes.joined(separator: " ")
            if table.columnCount <= 1 && table.rowCount == 0 && table.header.first?.isEmpty != false {
                return PreviewModel(url: url, type: type, modes: [Mode(title: "Empty", body: .message(title: "This table is empty", detail: "It has no rows."))], facts: facts, style: style)
            }
            return PreviewModel(url: url, type: type, modes: [Mode(title: "Table", body: .table(table))], facts: facts, notice: notice, style: style)
        } catch PreviewError.binary {
            return binary(url, type: type, style: style)
        } catch {
            return unreadable(url, type: type, reason: "\(error)", style: style)
        }
    }

    // MARK: Archives

    static func archive(_ url: URL, style: RenderStyle) -> PreviewModel {
        let listing = ArchiveReader.list(url)
        var facts = [listing.compression.map { "\(listing.format), \($0)" } ?? listing.format]
        if listing.encryptedHeaders || (listing.entries.isEmpty && listing.problem != nil) {
            let encrypted = listing.encryptedHeaders
            return PreviewModel(url: url, type: .archive, modes: [Mode(title: "Contents", body: .message(
                title: encrypted ? "This archive is encrypted" : "PeekPack can’t list this archive",
                detail: encrypted ? "Even the file names are encrypted, so its contents can’t be listed without the password. PeekPack never asks for it." : (listing.problem ?? "")))],
                facts: [ByteCount.string(listing.archiveBytes)], noticeIsProblem: true, style: style)
        }
        let files = listing.fileCount
        facts.append("\(files.formatted()) \(files == 1 ? "file" : "files")")
        // A size that takes too long to work out isn't given.
        if listing.entries.contains(where: { $0.size != nil }) || files == 0 { facts.append("\(ByteCount.string(listing.totalSize)) unpacked") }
        facts.append("\(ByteCount.string(listing.archiveBytes)) packed")
        var notes: [String] = []
        if listing.isEncrypted { notes.append("Encrypted: the files can’t be opened without the password, but their names are listed.") }
        if listing.isTruncated { notes.append("Showing the first \(ArchiveListing.maxEntries.formatted()) items.") }
        if let problem = listing.problem { notes.append(problem + " The items read before that are listed.") }
        return PreviewModel(url: url, type: .archive, modes: [Mode(title: "Contents", body: .archive(listing, ArchiveFolder.tree(from: listing.entries)))],
                            facts: facts, notice: notes.isEmpty ? nil : notes.joined(separator: " "),
                            noticeIsProblem: listing.problem != nil, style: style)
    }

    // MARK: Subtitles and notebooks

    static func subtitles(_ url: URL, style: RenderStyle) -> PreviewModel {
        switch loadText(url, limit: 8 * 1024 * 1024) {
        case .failure(.binary): return binary(url, type: .subtitles, style: style)
        case .failure(let error): return unreadable(url, type: .subtitles, reason: "\(error)", style: style)
        case .success(let loaded):
            let cues = SubtitleReader.parse(loaded.text)
            let source = CodeRenderer.attributed(loaded.text, tokens: [], style: style)
            let lines = lineCount(loaded.text)
            let format = url.pathExtension.lowercased() == "srt" ? "SubRip" : url.pathExtension.lowercased() == "sbv" ? "SBV" : "WebVTT"
            var facts = [format, "\(cues.count.formatted()) cues"]
            if let last = cues.last { facts.append(SubtitleReader.format(last.end)) }
            facts.append(loaded.encoding.rawValue)
            if cues.isEmpty {
                return PreviewModel(url: url, type: .subtitles, modes: [Mode(title: "Source", body: .code(source, lineCount: lines))], facts: facts,
                                    notice: "No cues were found, so the file is shown as text.", noticeIsProblem: true, style: style)
            }
            let cut = cues.count > cueLimit ? "The list shows the first \(cueLimit.formatted()) cues." : nil
            return PreviewModel(url: url, type: .subtitles,
                                modes: [Mode(title: "Cues", body: .rich(SubtitleRenderer.attributed(Array(cues.prefix(cueLimit)), style: style))), Mode(title: "Source", body: .code(source, lineCount: lines))],
                                facts: facts, notice: [truncationNotice(loaded), cut].compactMap { $0 }.joined(separator: " ").nilIfEmpty, style: style)
        }
    }

    static func notebook(_ url: URL, style: RenderStyle) -> PreviewModel {
        switch loadText(url, limit: notebookLimit) {
        case .failure(.binary): return binary(url, type: .notebook, style: style)
        case .failure(let error): return unreadable(url, type: .notebook, reason: "\(error)", style: style)
        case .success(let loaded):
            // Saved pictures make notebooks long; their JSON is coloured up to the size any text is.
            let shown = loaded.text.utf8.count > codeLimit ? String(decoding: Data(loaded.text.utf8.prefix(codeLimit)), as: UTF8.self) : loaded.text
            let source = CodeRenderer.attributed(shown, language: Language.named("json")!, style: style)
            let lines = lineCount(shown)
            let cut = shown.utf8.count < loaded.text.utf8.count ? " The JSON view shows the first \(ByteCount.string(Int64(codeLimit)))." : ""
            do {
                let book = try Notebook.parse(Data(loaded.text.utf8))
                let codeCells = book.cells.filter { $0.kind == .code }.count
                let facts = ["Notebook", book.kernel ?? book.language.capitalized, "\(book.cells.count) cells", "\(codeCells) code", ByteCount.string(loaded.totalBytes)]
                return PreviewModel(url: url, type: .notebook,
                                    modes: [Mode(title: "Cells", body: .rich(NotebookRenderer.attributed(book, style: style, baseURL: url.deletingLastPathComponent()))),
                                            Mode(title: "JSON", body: .code(source, lineCount: lines))],
                                    facts: facts, notice: "Saved outputs only. PeekPack never runs a notebook." + cut, style: style)
            } catch let failure as ParseFailure {
                return PreviewModel(url: url, type: .notebook, modes: [Mode(title: "JSON", body: .code(source, lineCount: lines))],
                                    facts: ["Notebook", ByteCount.string(loaded.totalBytes)], notice: "This notebook can’t be read. \(failure.description)", noticeIsProblem: true, style: style)
            } catch {
                return PreviewModel(url: url, type: .notebook, modes: [Mode(title: "JSON", body: .code(source, lineCount: lines))],
                                    facts: ["Notebook"], notice: "This notebook can’t be read.", noticeIsProblem: true, style: style)
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
