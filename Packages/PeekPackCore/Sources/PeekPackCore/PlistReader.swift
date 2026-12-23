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
        return convert(object, key: nil, depth: 0)
    }

    static func convert(_ object: Any, key: String?, depth: Int) -> DataNode {
        guard depth < 160 else { return DataNode(key: key, kind: .string, value: "…") }
        switch object {
        case let dict as [String: Any]:
            return DataNode(key: key, kind: .object, children: dict.keys.sorted().map { convert(dict[$0]!, key: $0, depth: depth + 1) })
        case let array as [Any]:
            return DataNode(key: key, kind: .array, children: array.enumerated().map { convert($1, key: "\($0)", depth: depth + 1) })
        case let string as String:
            return DataNode(key: key, kind: .string, value: string)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return DataNode(key: key, kind: .bool, value: number.boolValue ? "true" : "false") }
            return DataNode(key: key, kind: .number, value: number.stringValue)
        case let date as Date:
            return DataNode(key: key, kind: .date, value: ISO8601DateFormatter().string(from: date))
        case let data as Data:
            return DataNode(key: key, kind: .data, value: ByteCount.string(Int64(data.count)))
        default:
            return DataNode(key: key, kind: .string, value: String(describing: object))
        }
    }

    /// A binary plist as readable XML text, for the raw view.
    public static func xmlText(fromBinary data: Data) -> String? {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let xml = try? PropertyListSerialization.data(fromPropertyList: object, format: .xml, options: 0) else { return nil }
        return String(decoding: xml, as: UTF8.self)
    }
}
