import Foundation
import Yams

/// YAML through Yams (LibYAML), converted to a data tree in document order.
/// Several documents in one file (separated by ---) become an array of documents.
public enum YAMLReader {
    public static func parse(_ text: String) throws -> DataNode {
        var documents: [Node] = []
        do {
            // The parser is driven directly: the lazy sequence form stops quietly at an error.
            let parser = try Parser(yaml: text)
            while let node = try parser.nextRoot() { documents.append(node) }
        } catch let error as YamlError {
            throw failure(from: error)
        }
        if documents.isEmpty { return DataNode(key: nil, kind: .null) }
        if documents.count == 1 { return convert(documents[0], key: nil, depth: 0) }
        return DataNode(key: nil, kind: .array, children: documents.enumerated().map { convert($1, key: "Document \($0 + 1)", depth: 0) })
    }

    static func failure(from error: YamlError) -> ParseFailure {
        switch error {
        case let .scanner(_, problem, mark, _), let .parser(_, problem, mark, _), let .composer(_, problem, mark, _):
            return ParseFailure(message: problem.prefix(1).uppercased() + problem.dropFirst(), line: mark.line, column: mark.column)
        default:
            return ParseFailure(message: String(describing: error))
        }
    }

    static func convert(_ node: Node, key: String?, depth: Int) -> DataNode {
        guard depth < 160 else { return DataNode(key: key, kind: .string, value: "…") }
        switch node {
        case let .scalar(scalar):
            let tag = node.tag.description
            if tag.hasSuffix(":null") { return DataNode(key: key, kind: .null) }
            if tag.hasSuffix(":bool") { return DataNode(key: key, kind: .bool, value: scalar.string) }
            if tag.hasSuffix(":int") || tag.hasSuffix(":float") { return DataNode(key: key, kind: .number, value: scalar.string) }
            if tag.hasSuffix(":timestamp") { return DataNode(key: key, kind: .date, value: scalar.string) }
            return DataNode(key: key, kind: .string, value: scalar.string)
        case let .mapping(mapping):
            let children = mapping.map { pair -> DataNode in
                let name = pair.key.scalar?.string ?? "\(pair.key)"
                return convert(pair.value, key: name, depth: depth + 1)
            }
            return DataNode(key: key, kind: .object, children: children)
        case let .sequence(sequence):
            return DataNode(key: key, kind: .array, children: sequence.enumerated().map { convert($1, key: "\($0)", depth: depth + 1) })
        case let .alias(alias):
            return DataNode(key: key, kind: .string, value: "*" + alias.anchor.rawValue)
        }
    }
}
