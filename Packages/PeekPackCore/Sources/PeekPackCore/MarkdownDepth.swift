import cmark_gfm
import cmark_gfm_extensions
import Foundation

/// How deeply a Markdown document's blocks and emphasis are nested. swift-markdown and the renderer
/// call themselves for each level; cmark doesn't, so it can count levels in any file.
public enum MarkdownDepth {
    public static let limit = 100

    public static func isTooDeep(_ text: String) -> Bool {
        cmark_gfm_core_extensions_ensure_registered()
        guard let parser = cmark_parser_new(CMARK_OPT_DEFAULT) else { return false }
        defer { cmark_parser_free(parser) }
        for name in ["table", "strikethrough", "tasklist"] {
            if let known = cmark_find_syntax_extension(name) { cmark_parser_attach_syntax_extension(parser, known) }
        }
        var text = text
        text.withUTF8 { bytes in
            bytes.withMemoryRebound(to: CChar.self) { cmark_parser_feed(parser, $0.baseAddress, $0.count) }
        }
        guard let document = cmark_parser_finish(parser) else { return false }
        defer { cmark_node_free(document) }
        guard let iterator = cmark_iter_new(document) else { return false }
        defer { cmark_iter_free(iterator) }
        var depth = 0
        while true {
            switch cmark_iter_next(iterator) {
            case CMARK_EVENT_ENTER:
                // Leaves have no matching exit event.
                if cmark_node_first_child(cmark_iter_get_node(iterator)) != nil { depth += 1 }
                if depth > limit { return true }
            case CMARK_EVENT_EXIT:
                if cmark_node_first_child(cmark_iter_get_node(iterator)) != nil { depth -= 1 }
            case CMARK_EVENT_DONE, CMARK_EVENT_NONE:
                return false
            default:
                return false
            }
        }
    }
}
