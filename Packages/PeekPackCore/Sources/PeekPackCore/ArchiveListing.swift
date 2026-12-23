import CArchive
import Foundation

public struct ArchiveEntry: Sendable, Equatable {
    public var path: String
    public var size: Int64?
    public var modified: Date?
    public var isDirectory: Bool
    public var linkTarget: String?
    public var isEncrypted: Bool

    public init(path: String, size: Int64?, modified: Date?, isDirectory: Bool, linkTarget: String? = nil, isEncrypted: Bool = false) {
        self.path = path
        self.size = size
        self.modified = modified
        self.isDirectory = isDirectory
        self.linkTarget = linkTarget
        self.isEncrypted = isEncrypted
    }

    public var name: String { (path as NSString).lastPathComponent }
}

/// What is inside an archive, read from its headers only: nothing is extracted or written.
public struct ArchiveListing: Sendable {
    public var format: String
    public var compression: String?
    public var entries: [ArchiveEntry]
    public var isTruncated: Bool
    /// Set when reading stopped early; the entries before it are still listed.
    public var problem: String?
    public var isEncrypted: Bool { entries.contains { $0.isEncrypted } || encryptedHeaders }
    /// The file names themselves are encrypted (7z with encrypted headers), so nothing can be listed.
    public var encryptedHeaders: Bool
    public var archiveBytes: Int64

    public var fileCount: Int { entries.filter { !$0.isDirectory }.count }
    public var totalSize: Int64 { entries.reduce(0) { $0 + ($1.size ?? 0) } }

    public static let maxEntries = 20_000
}

public enum ArchiveReader {
    /// Lists an archive with the system's libarchive. A single compressed file (.gz, .bz2, .xz)
    /// is listed as the one file inside it.
    public static func list(_ url: URL, maxEntries: Int = ArchiveListing.maxEntries) -> ArchiveListing {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        var listing = read(url, raw: false, maxEntries: maxEntries)
        listing.archiveBytes = size
        if listing.entries.isEmpty, listing.problem != nil, !listing.encryptedHeaders {
            // Not a container: maybe a single compressed stream.
            var raw = read(url, raw: true, maxEntries: 1)
            if raw.problem == nil, raw.compression != nil, var only = raw.entries.first {
                var name = url.lastPathComponent
                for ext in [".gz", ".gzip", ".bz2", ".xz", ".lzma", ".z", ".zst", ".lz4"] where name.lowercased().hasSuffix(ext) {
                    name = String(name.dropLast(ext.count))
                }
                only.path = name
                only.modified = only.modified ?? (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                raw.entries = [only]
                raw.format = "Compressed file"
                raw.archiveBytes = size
                return raw
            }
        }
        return listing
    }

    static func read(_ url: URL, raw: Bool, maxEntries: Int) -> ArchiveListing {
        var listing = ArchiveListing(format: "Archive", compression: nil, entries: [], isTruncated: false, problem: nil, encryptedHeaders: false, archiveBytes: 0)
        guard let archive = archive_read_new() else {
            listing.problem = "The archive reader couldn't start."
            return listing
        }
        defer { archive_read_free(archive) }
        archive_read_support_filter_all(archive)
        if raw {
            archive_read_support_format_raw(archive)
        } else {
            archive_read_support_format_all(archive)
            archive_read_support_format_empty(archive)
        }
        guard archive_read_open_filename(archive, url.path, 64 * 1024) == PEEK_ARCHIVE_OK else {
            listing.problem = describe(archive)
            return listing
        }
        var entry: OpaquePointer?
        while true {
            let status = archive_read_next_header(archive, &entry)
            if status == PEEK_ARCHIVE_EOF { break }
            if status < PEEK_ARCHIVE_WARN || entry == nil {
                let message = describe(archive)
                if message.lowercased().contains("encrypt") || message.lowercased().contains("passphrase") {
                    listing.encryptedHeaders = listing.entries.isEmpty
                }
                listing.problem = message
                break
            }
            guard let entry else { break }
            listing.entries.append(makeEntry(entry, raw: raw))
            if listing.entries.count == 1 {
                listing.format = formatName(archive)
                listing.compression = compressionName(archive)
            }
            // Raw streams have one entry and are read only to count their size.
            if raw {
                listing.entries[0].size = rawSize(archive)
                break
            }
            if listing.entries.count >= maxEntries {
                listing.isTruncated = true
                break
            }
            if archive_read_data_skip(archive) < PEEK_ARCHIVE_WARN {
                let message = describe(archive)
                if !(message.lowercased().contains("encrypt")) { listing.problem = message; break }
            }
        }
        if listing.entries.isEmpty && listing.problem == nil {
            listing.format = formatName(archive)
            listing.compression = compressionName(archive)
        }
        return listing
    }

    static func makeEntry(_ entry: OpaquePointer, raw: Bool) -> ArchiveEntry {
        let path: String
        if let utf8 = archive_entry_pathname_utf8(entry) { path = String(cString: utf8) }
        else if let name = archive_entry_pathname(entry) { path = String(cString: name) }
        else { path = "data" }
        let type = archive_entry_filetype(entry) & 0o170000
        let isDirectory = type == 0o040000 || path.hasSuffix("/")
        let size: Int64? = archive_entry_size_is_set(entry) != 0 ? archive_entry_size(entry) : nil
        let modified: Date? = archive_entry_mtime_is_set(entry) != 0 ? Date(timeIntervalSince1970: TimeInterval(archive_entry_mtime(entry))) : nil
        let link = type == 0o120000 ? archive_entry_symlink(entry).map { String(cString: $0) } : nil
        let encrypted = archive_entry_is_encrypted(entry) != 0
        var clean = path
        while clean.hasPrefix("./") { clean.removeFirst(2) }
        if clean.hasSuffix("/") { clean.removeLast() }
        return ArchiveEntry(path: clean.isEmpty ? path : clean, size: isDirectory ? nil : size, modified: modified, isDirectory: isDirectory, linkTarget: link, isEncrypted: encrypted)
    }

    /// Size of a single compressed stream, by decompressing it into a scratch buffer (capped at 4 GB of output).
    static func rawSize(_ archive: OpaquePointer) -> Int64? {
        var total: Int64 = 0
        var buffer = [UInt8](repeating: 0, count: 256 * 1024)
        while total < 4 * 1024 * 1024 * 1024 {
            let n = buffer.withUnsafeMutableBytes { archive_read_data(archive, $0.baseAddress, $0.count) }
            if n == 0 { return total }
            if n < 0 { return nil }
            total += Int64(n)
        }
        return nil
    }

    static func describe(_ archive: OpaquePointer) -> String {
        guard let message = archive_error_string(archive) else { return "The archive can't be read." }
        let text = String(cString: message)
        let lower = text.lowercased()
        if lower.contains("unrecognized archive format") { return "This file isn't an archive PeekPack can read, or it is damaged." }
        if lower.contains("truncated") || lower.contains("premature end") { return "The archive is incomplete: it ends before its last file." }
        if lower.contains("encrypt") || lower.contains("passphrase") { return "This archive is encrypted. Its file names can't be read without the password." }
        return text.prefix(1).uppercased() + text.dropFirst() + (text.hasSuffix(".") ? "" : ".")
    }

    static func formatName(_ archive: OpaquePointer) -> String {
        guard let name = archive_format_name(archive) else { return "Archive" }
        let raw = String(cString: name).lowercased()
        if raw.contains("zip") { return "ZIP" }
        if raw.contains("7-zip") || raw.contains("7zip") { return "7-Zip" }
        if raw.contains("rar5") { return "RAR 5" }
        if raw.contains("rar") { return "RAR" }
        if raw.contains("tar") || raw.contains("ustar") || raw.contains("pax") || raw.contains("gnu") { return "Tar" }
        if raw.contains("cpio") { return "cpio" }
        if raw.contains("iso") { return "ISO 9660" }
        if raw.contains("xar") { return "XAR" }
        if raw.contains("raw") { return "Compressed file" }
        if raw.contains("empty") { return "Empty archive" }
        return String(cString: name)
    }

    static func compressionName(_ archive: OpaquePointer) -> String? {
        let count = archive_filter_count(archive)
        guard count > 1 else { return nil }
        for index in 0..<(count - 1) {
            guard let name = archive_filter_name(archive, index) else { continue }
            switch String(cString: name).lowercased() {
            case "gzip": return "gzip"
            case "bzip2": return "bzip2"
            case "xz": return "xz"
            case "lzma": return "LZMA"
            case "zstd": return "Zstandard"
            case "lz4": return "LZ4"
            case "compress (.z)": return "compress"
            case "none": continue
            case let other: return other
            }
        }
        return nil
    }
}

/// A folder in an archive's listing, built from the flat paths (folders that have no entry of
/// their own are added).
public final class ArchiveFolder: Sendable, Identifiable {
    public let name: String
    public let entry: ArchiveEntry?
    public let children: [ArchiveFolder]

    public init(name: String, entry: ArchiveEntry?, children: [ArchiveFolder]) {
        self.name = name
        self.entry = entry
        self.children = children
    }

    public var id: ObjectIdentifier { ObjectIdentifier(self) }
    public var isDirectory: Bool { entry?.isDirectory ?? true }

    /// Total size of the files below this folder.
    public var size: Int64 {
        if let entry, !entry.isDirectory { return entry.size ?? 0 }
        return children.reduce(0) { $0 + $1.size }
    }

    public var latestModified: Date? {
        if let entry, !entry.isDirectory { return entry.modified }
        return children.compactMap(\.latestModified).max() ?? entry?.modified
    }

    public static func tree(from entries: [ArchiveEntry]) -> [ArchiveFolder] {
        final class Draft {
            var entry: ArchiveEntry?
            var order: [String] = []
            var children: [String: Draft] = [:]
            func child(_ name: String) -> Draft {
                if let existing = children[name] { return existing }
                let made = Draft()
                children[name] = made
                order.append(name)
                return made
            }
            func freeze(name: String) -> ArchiveFolder {
                let kids = order.map { children[$0]!.freeze(name: $0) }
                    .sorted { a, b in
                        if a.isDirectory != b.isDirectory { return a.isDirectory }
                        return a.name.localizedStandardCompare(b.name) == .orderedAscending
                    }
                return ArchiveFolder(name: name, entry: entry, children: kids)
            }
        }
        let root = Draft()
        for entry in entries {
            // Skip macOS resource-fork clutter in zips made by Finder.
            if entry.path.hasPrefix("__MACOSX") || entry.name == ".DS_Store" { continue }
            let parts = entry.path.split(separator: "/").map(String.init)
            guard !parts.isEmpty else { continue }
            var node = root
            for part in parts { node = node.child(part) }
            node.entry = entry
        }
        return root.freeze(name: "").children
    }
}
