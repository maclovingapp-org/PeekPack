import Foundation

/// Property lists: XML ones keep their key order; binary ones are read by Foundation and
/// shown with their keys sorted.
public enum PlistReader {
    public static func parse(_ data: Data) throws -> DataNode {
        if data.starts(with: Array("bplist".utf8)) {
            return try parseBinary(data)
        }
        let xml = try XMLTreeReader.parse(data)
        guard xml.key == "plist" else {
            // An OpenStep-style or other plist: let Foundation read it.
            return try parseBinary(data)
        }
        guard let top = xml.children.first(where: { $0.kind == .element }) else { return DataNode(key: nil, kind: .null) }
        return try convert(top, key: nil)
    }

    static func convert(_ element: DataNode, key: String?) throws -> DataNode {
        switch element.key {
        case "dict":
            var children: [DataNode] = []
            var pendingKey: String?
            for child in element.children where child.kind == .element {
                if child.key == "key" { pendingKey = child.value ?? ""; continue }
                children.append(try convert(child, key: pendingKey ?? ""))
                pendingKey = nil
            }
            return DataNode(key: key, kind: .object, children: children)
        case "array":
            let items = element.children.filter { $0.kind == .element }
            return DataNode(key: key, kind: .array, children: try items.enumerated().map { try convert($1, key: "\($0)") })
        case "string": return DataNode(key: key, kind: .string, value: element.value ?? "")
        case "integer", "real": return DataNode(key: key, kind: .number, value: element.value ?? "0")
        case "true": return DataNode(key: key, kind: .bool, value: "true")
        case "false": return DataNode(key: key, kind: .bool, value: "false")
        case "date": return DataNode(key: key, kind: .date, value: element.value ?? "")
        case "data":
            let base64 = (element.value ?? "").filter { !$0.isWhitespace }
            let count = Data(base64Encoded: base64)?.count ?? 0
            return DataNode(key: key, kind: .data, value: ByteCount.string(Int64(count)))
        default:
            throw ParseFailure(message: "Unknown property list element <\(element.key ?? "")>")
        }
    }

    static func parseBinary(_ data: Data) throws -> DataNode {
        let object: Any
        do {
            object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw ParseFailure(message: "This property list can't be read: \((error as NSError).localizedDescription)")
        }
        return try convertWithinLimits(object)
    }

    /// Objects in a binary property list can be shared, so a small file can stand for billions of values.
    static func convertWithinLimits(_ object: Any) throws -> DataNode {
        try convert(object, key: nil, depth: 0, budget: NodeBudget())
    }

    private static func convert(_ object: Any, key: String?, depth: Int, budget: NodeBudget) throws -> DataNode {
        guard depth < ReadingLimits.maxDepth else { return DataNode(key: key, kind: .string, value: "…") }
        try budget.take()
        switch object {
        case let dict as [String: Any]:
            return DataNode(key: key, kind: .object, children: try dict.keys.sorted().map { try convert(dict[$0]!, key: $0, depth: depth + 1, budget: budget) })
        case let array as [Any]:
            return DataNode(key: key, kind: .array, children: try array.enumerated().map { try convert($1, key: "\($0)", depth: depth + 1, budget: budget) })
        case let string as String:
            return DataNode(key: key, kind: .string, value: string)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return DataNode(key: key, kind: .bool, value: number.boolValue ? "true" : "false") }
            return DataNode(key: key, kind: .number, value: number.stringValue)
        case let date as Date:
            return DataNode(key: key, kind: .date, value: date.formatted(.iso8601))
        case let data as Data:
            return DataNode(key: key, kind: .data, value: ByteCount.string(Int64(data.count)))
        default:
            return DataNode(key: key, kind: .string, value: String(describing: object))
        }
    }

    /// A binary plist as readable XML text, for the raw view. Only for one that `parse` accepted: a
    /// value the file stores once is written out everywhere it is used, so the text is limited too.
    public static func xmlText(fromBinary data: Data, maxBytes: Int = 16 << 20) -> String? {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              textBytes(object, limit: maxBytes) <= maxBytes,
              let xml = try? PropertyListSerialization.data(fromPropertyList: object, format: .xml, options: 0) else { return nil }
        return String(decoding: xml, as: UTF8.self)
    }

    /// Roughly how long the object is written out, counting stops after `limit`.
    private static func textBytes(_ object: Any, limit: Int, depth: Int = 0) -> Int {
        guard depth < 512 else { return limit + 1 }
        var total = 16 + depth
        switch object {
        case let dict as [String: Any]:
            for (key, value) in dict where total <= limit { total += key.utf8.count + 16 + textBytes(value, limit: limit - total, depth: depth + 1) }
        case let array as [Any]:
            for value in array where total <= limit { total += textBytes(value, limit: limit - total, depth: depth + 1) }
        case let string as String: total += string.utf8.count
        case let data as Data: total += data.count * 4 / 3
        default: break
        }
        return total
    }
}
