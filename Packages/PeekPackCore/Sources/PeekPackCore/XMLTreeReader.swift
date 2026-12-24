import Foundation

/// XML as a tree of elements, attributes and text, in document order. External entities and
/// DTDs are never fetched or resolved.
public enum XMLTreeReader {
    public static func parse(_ data: Data) throws -> DataNode {
        let builder = TreeBuilder()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.delegate = builder
        let isWellFormed = parser.parse()
        if let limit = builder.limit { throw limit }
        if !isWellFormed {
            let error = parser.parserError as NSError?
            let reason = builder.failureReason ?? error?.localizedDescription ?? "The XML is not well formed"
            throw ParseFailure(message: reason, line: parser.lineNumber, column: parser.columnNumber)
        }
        guard let root = builder.root else { throw ParseFailure(message: "The document has no root element") }
        return root
    }

    final class Element {
        let name: String
        var children: [DataNode] = []
        var text = ""
        var pendingValue: String?
        init(name: String) { self.name = name }
    }

    final class TreeBuilder: NSObject, XMLParserDelegate {
        var stack: [Element] = []
        var root: DataNode?
        var failureReason: String?
        var limit: ParseFailure?
        var nodes = 0

        /// Stops reading a document that is nested too deeply or holds too many values.
        private func checkLimits(_ parser: XMLParser, adding count: Int) {
            nodes += count
            if nodes > ReadingLimits.maxNodes {
                limit = ReadingLimits.tooManyValues
            } else if stack.count >= ReadingLimits.maxDepth {
                limit = ParseFailure(message: "It is nested more than \(ReadingLimits.maxDepth) levels deep, too many for a tree.", isLimit: true)
            }
            if limit != nil { parser.abortParsing() }
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            guard limit == nil else { return }
            checkLimits(parser, adding: 1 + attributeDict.count)
            let element = Element(name: elementName)
            // XMLParser gives attributes unordered; sort them so the tree is stable.
            for name in attributeDict.keys.sorted() {
                element.children.append(DataNode(key: "@" + name, kind: .attribute, value: attributeDict[name]))
            }
            stack.append(element)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text += string
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            stack.last?.text += String(decoding: CDATABlock, as: UTF8.self)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            guard let element = stack.popLast() else { return }
            flushText(into: element)
            let hasElementChildren = element.children.contains { $0.kind == .element || $0.kind == .text }
            var children = element.children
            var value: String? = nil
            if !hasElementChildren {
                // A leaf element: its text is its value.
                value = element.pendingValue
            } else if let text = element.pendingValue {
                children.append(DataNode(key: "#text", kind: .text, value: text))
            }
            let node = DataNode(key: element.name, kind: .element, value: value, children: children)
            if let parent = stack.last {
                flushText(into: parent)
                parent.children.append(node)
            } else {
                root = node
            }
        }

        func flushText(into element: Element) {
            let trimmed = element.text.trimmingCharacters(in: .whitespacesAndNewlines)
            element.text = ""
            guard !trimmed.isEmpty else { return }
            if element.children.contains(where: { $0.kind == .element }) {
                element.children.append(DataNode(key: "#text", kind: .text, value: trimmed))
            } else {
                element.pendingValue = (element.pendingValue.map { $0 + " " } ?? "") + trimmed
            }
        }

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            if failureReason == nil { failureReason = Self.describe(parseError as NSError) }
        }

        static func describe(_ error: NSError) -> String {
            switch error.code {
            case 76, 73: "A tag isn't closed, or tags are closed in the wrong order"
            case 4, 5: "The document is empty or ends too early"
            case 9: "Invalid character"
            case 41: "An attribute has no value in quotes"
            case 111: "The document has more than one root element, or text after its end"
            default: error.localizedDescription
            }
        }
    }
}
