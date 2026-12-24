import Foundation

/// One node of a structured document (JSON, YAML, TOML, XML or a property list), in document order.
public final class DataNode: Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case object, array, string, number, bool, null, date, data, element, attribute, text
    }

    public let key: String?
    public let kind: Kind
    /// The scalar value as it should be shown (for containers: nil).
    public let value: String?
    public let children: [DataNode]

    public init(key: String?, kind: Kind, value: String? = nil, children: [DataNode] = []) {
        self.key = key
        self.kind = kind
        self.value = value
        self.children = children
    }

    public var id: ObjectIdentifier { ObjectIdentifier(self) }
    public var isContainer: Bool { kind == .object || kind == .array || kind == .element }

    /// "3 keys", "12 items", or the scalar value.
    public var summary: String {
        switch kind {
        case .object: children.count == 1 ? "1 key" : "\(children.count) keys"
        case .array: children.count == 1 ? "1 item" : "\(children.count) items"
        case .element:
            if let value, children.allSatisfy({ $0.kind == .attribute }) { value }
            else { children.count == 1 ? "1 child" : "\(children.count) children" }
        case .null: "null"
        default: value ?? ""
        }
    }

    /// Total number of nodes, for the header ("1,204 values").
    public var nodeCount: Int { 1 + children.reduce(0) { $0 + $1.nodeCount } }

    public var depth: Int { 1 + (children.map(\.depth).max() ?? 0) }
}

/// A structured document that failed to parse: what went wrong and where.
public struct ParseFailure: Error, Sendable, Equatable {
    public var message: String
    public var line: Int?
    public var column: Int?
    /// The document isn't broken; it is larger than PeekPack shows as a tree.
    public var isLimit: Bool

    public init(message: String, line: Int? = nil, column: Int? = nil, isLimit: Bool = false) {
        self.message = message
        self.line = line
        self.column = column
        self.isLimit = isLimit
    }

    public var description: String {
        switch (line, column) {
        case let (line?, column?): "Line \(line), column \(column): \(message)"
        case let (line?, nil): "Line \(line): \(message)"
        default: message
        }
    }
}

public enum DataFormat: String, Sendable {
    case json = "JSON", jsonLines = "JSON Lines", yaml = "YAML", toml = "TOML", xml = "XML", propertyList = "Property list"
}

public enum DataDocument {
    /// Parses text in the format the file's type and name suggest.
    public static func parse(_ text: String, type: SpecimenType, fileName: String) -> Result<(DataNode, DataFormat), ParseFailure> {
        // The readers call themselves for each level of nesting.
        ReadingLimits.withLargeStack { read(text, type: type, fileName: fileName) }
    }

    private static func read(_ text: String, type: SpecimenType, fileName: String) -> Result<(DataNode, DataFormat), ParseFailure> {
        let ext = (fileName as NSString).pathExtension.lowercased()
        do {
            switch type {
            case .json:
                if ext == "jsonl" || ext == "ndjson" { return .success((try JSONReader.parseLines(text), .jsonLines)) }
                return .success((try JSONReader.parse(text), .json))
            case .yaml: return .success((try YAMLReader.parse(text), .yaml))
            case .toml: return .success((try TOMLReader.parse(text), .toml))
            case .xml: return .success((try XMLTreeReader.parse(Data(text.utf8)), .xml))
            case .propertyList: return .success((try PlistReader.parse(Data(text.utf8)), .propertyList))
            default: return .failure(ParseFailure(message: "Not a structured document."))
            }
        } catch let failure as ParseFailure {
            return .failure(failure)
        } catch {
            return .failure(ParseFailure(message: String(describing: error)))
        }
    }
}
