import CYaml
import Foundation
import Yams

/// YAML through Yams (LibYAML), converted to a data tree in document order.
/// Several documents in one file (separated by ---) become an array of documents.
public enum YAMLReader {
    public static func parse(_ text: String) throws -> DataNode {
        // Aliases repeat what they point at, so nine short lines can stand for a billion values.
        // Yams expands them all; count first.
        guard expandedSize(of: text) <= ReadingLimits.maxNodes else { throw ReadingLimits.tooManyValues }
        // Yams calls itself for each level, up to LibYAML's thousand.
        return try ReadingLimits.withLargeStack { Result { try read(text) } }.get()
    }

    /// How many values the text stands for once its aliases are replaced, up to `Int.max`. A syntax
    /// error ends the count; Yams then reports it.
    static func expandedSize(of text: String) -> Int {
        var parser = yaml_parser_t()
        guard yaml_parser_initialize(&parser) == 1 else { return 0 }
        defer { yaml_parser_delete(&parser) }
        yaml_parser_set_encoding(&parser, YAML_UTF8_ENCODING)
        var text = text
        return text.withUTF8 { bytes in
            yaml_parser_set_input_string(&parser, bytes.baseAddress, bytes.count)
            var sizes: [String: Int] = [:]
            var open: [(anchor: String?, size: Int)] = []
            var total = 0
            func name(_ pointer: UnsafeMutablePointer<yaml_char_t>?) -> String? { pointer.map { String(cString: $0) } }
            func add(_ size: Int, anchor: String?) {
                if let anchor { sizes[anchor] = size }
                let current = open.last?.size ?? total
                let (sum, overflow) = current.addingReportingOverflow(size)
                if open.isEmpty { total = overflow ? .max : sum } else { open[open.count - 1].size = overflow ? .max : sum }
            }
            while true {
                var event = yaml_event_t()
                guard yaml_parser_parse(&parser, &event) == 1 else { break }
                defer { yaml_event_delete(&event) }
                switch event.type {
                case YAML_STREAM_END_EVENT: return total
                case YAML_SCALAR_EVENT: add(1, anchor: name(event.data.scalar.anchor))
                case YAML_ALIAS_EVENT: add(name(event.data.alias.anchor).flatMap { sizes[$0] } ?? 1, anchor: nil)
                case YAML_SEQUENCE_START_EVENT: open.append((name(event.data.sequence_start.anchor), 1))
                case YAML_MAPPING_START_EVENT: open.append((name(event.data.mapping_start.anchor), 1))
                case YAML_SEQUENCE_END_EVENT, YAML_MAPPING_END_EVENT:
                    if let closed = open.popLast() { add(closed.size, anchor: closed.anchor) }
                default: break
                }
            }
            return open.reduce(total) { $0.addingReportingOverflow($1.size).overflow ? .max : $0 + $1.size }
        }
    }

    private static func read(_ text: String) throws -> DataNode {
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
        guard depth < ReadingLimits.maxDepth else { return DataNode(key: key, kind: .string, value: "…") }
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
