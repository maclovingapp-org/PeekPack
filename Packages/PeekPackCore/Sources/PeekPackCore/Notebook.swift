import Foundation

/// A Jupyter notebook as cells and their saved outputs. Nothing is ever run.
public struct Notebook: Sendable {
    public enum CellKind: String, Sendable { case code, markdown, raw }

    public enum Output: Sendable, Equatable {
        case stream(name: String, text: String)
        case text(String)
        case image(Data, format: String)
        case error(name: String, value: String, traceback: String)
        case omitted(String)
    }

    public struct Cell: Sendable {
        public var kind: CellKind
        public var source: String
        public var executionCount: Int?
        public var outputs: [Output]
    }

    public var language: String
    public var kernel: String?
    public var cells: [Cell]

    public static func parse(_ data: Data) throws -> Notebook {
        let json: Any
        do {
            json = try JSONSerialization.jsonObject(with: data)
        } catch {
            // Let the JSON reader say where it breaks.
            _ = try JSONReader.parse(String(decoding: data, as: UTF8.self))
            throw ParseFailure(message: "This notebook isn't valid JSON.")
        }
        guard let root = json as? [String: Any] else { throw ParseFailure(message: "This isn't a Jupyter notebook: the top level isn't an object.") }
        let metadata = root["metadata"] as? [String: Any]
        let languageInfo = metadata?["language_info"] as? [String: Any]
        let kernelSpec = metadata?["kernelspec"] as? [String: Any]
        let language = (languageInfo?["name"] as? String) ?? (kernelSpec?["language"] as? String) ?? "python"
        var rawCells = root["cells"] as? [[String: Any]]
        if rawCells == nil, let worksheets = root["worksheets"] as? [[String: Any]] {
            rawCells = worksheets.first?["cells"] as? [[String: Any]] // nbformat 3
        }
        guard let rawCells else { throw ParseFailure(message: "This isn't a Jupyter notebook: it has no cells.") }
        let cells = rawCells.map { cell -> Cell in
            let kind = CellKind(rawValue: cell["cell_type"] as? String ?? "raw") ?? .raw
            let source = joined(cell["source"] ?? cell["input"])
            let count = cell["execution_count"] as? Int ?? cell["prompt_number"] as? Int
            let outputs = (cell["outputs"] as? [[String: Any]] ?? []).compactMap(output)
            return Cell(kind: kind, source: source, executionCount: count, outputs: outputs)
        }
        return Notebook(language: language, kernel: kernelSpec?["display_name"] as? String, cells: cells)
    }

    static func joined(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let lines = value as? [String] { return lines.joined() }
        return ""
    }

    static func output(_ raw: [String: Any]) -> Output? {
        switch raw["output_type"] as? String {
        case "stream":
            return .stream(name: raw["name"] as? String ?? "stdout", text: stripANSI(joined(raw["text"])))
        case "error", "pyerr":
            let traceback = (raw["traceback"] as? [String] ?? []).map(stripANSI).joined(separator: "\n")
            return .error(name: raw["ename"] as? String ?? "Error", value: raw["evalue"] as? String ?? "", traceback: traceback)
        case "execute_result", "display_data", "pyout":
            let data = raw["data"] as? [String: Any] ?? raw
            for format in ["image/png", "image/jpeg", "png", "jpeg"] {
                if let base64 = data[format] as? String ?? (data[format] as? [String])?.joined(),
                   let bytes = Data(base64Encoded: base64.filter { !$0.isWhitespace }) {
                    return .image(bytes, format: format.contains("png") ? "png" : "jpeg")
                }
            }
            if data["text/plain"] != nil || data["text"] != nil {
                return .text(stripANSI(joined(data["text/plain"] ?? data["text"])))
            }
            if data["text/html"] != nil { return .omitted("HTML output (not shown, PeekPack never runs page content)") }
            if let first = data.keys.first { return .omitted("\(first) output (not shown)") }
            return nil
        default:
            return nil
        }
    }

    /// Removes terminal colour codes from tracebacks.
    static func stripANSI(_ text: String) -> String {
        guard text.contains("\u{1B}") else { return text }
        var out = ""
        var skipping = false
        for scalar in text.unicodeScalars {
            if scalar == "\u{1B}" { skipping = true; continue }
            if skipping {
                if (scalar.value >= 64 && scalar.value <= 126) && scalar != "[" { skipping = false }
                continue
            }
            out.unicodeScalars.append(scalar)
        }
        return out
    }
}
