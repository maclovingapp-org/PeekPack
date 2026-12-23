import AppKit

/// Builds read-only, selectable text views on TextKit 1 (non-contiguous layout keeps large files
/// quick; tables and blocks in Markdown need TextKit 1).
@MainActor
enum TextViews {
    static func code(_ text: NSAttributedString, lineCount: Int, style: RenderStyle) -> NSScrollView {
        let (scroll, textView) = make(paper: style.theme.paper)
        textView.textContainerInset = NSSize(width: 10, height: 12)
        let wrap = style.settings.wrapLines
        scroll.hasHorizontalScroller = !wrap
        textView.isHorizontallyResizable = !wrap
        textView.textContainer?.widthTracksTextView = wrap
        if !wrap {
            textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        }
        textView.textStorage?.setAttributedString(text)
        startAtTheTop(textView)
        if style.settings.showLineNumbers {
            let ruler = LineNumberRuler(textView: textView, lineCount: lineCount, style: style)
            scroll.verticalRulerView = ruler
            scroll.hasVerticalRuler = true
            scroll.rulersVisible = true
        }
        textView.setAccessibilityLabel("File contents")
        return scroll
    }

    static func rich(_ text: NSAttributedString, style: RenderStyle) -> NSScrollView {
        let (scroll, textView) = make(paper: style.theme.paper)
        textView.textContainerInset = NSSize(width: 28, height: 24)
        textView.textContainer?.widthTracksTextView = true
        textView.isHorizontallyResizable = false
        textView.textStorage?.setAttributedString(text)
        startAtTheTop(textView)
        textView.isAutomaticLinkDetectionEnabled = false
        textView.linkTextAttributes = [.foregroundColor: style.theme.link, .underlineStyle: NSUnderlineStyle.single.rawValue, .cursor: NSCursor.pointingHand]
        textView.setAccessibilityLabel("Rendered document")
        return scroll
    }

    /// Setting the text leaves the insertion point at its end; when Quick Look makes the view first responder
    /// it scrolls to show it, so every file would open at its last line.
    private static func startAtTheTop(_ textView: NSTextView) {
        textView.setSelectedRange(NSRange(location: 0, length: 0))
    }

    static func make(paper: NSColor) -> (NSScrollView, NSTextView) {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        layout.allowsNonContiguousLayout = true
        layout.usesFontLeading = true
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 600, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = 4
        layout.addTextContainer(container)
        let textView = NSTextView(frame: .zero, textContainer: container)
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.importsGraphics = false
        textView.drawsBackground = true
        textView.backgroundColor = paper
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.autoresizingMask = [.width]
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.selectedTextAttributes = [.backgroundColor: PP.Ink.selection]
        let scroll = PreviewScrollView()
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = paper
        scroll.borderType = .noBorder
        return (scroll, textView)
    }
}

/// A scroll view that keeps the first line at the top until the person scrolls. Quick Look lays a preview
/// out taller than its panel and then shrinks it, and AppKit keeps the bottom edge where it was, so without
/// this every long file opened at (or near) its end.
final class PreviewScrollView: NSScrollView {
    private(set) var hasBeenScrolled = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        automaticallyAdjustsContentInsets = false
        NotificationCenter.default.addObserver(self, selector: #selector(liveScrollStarted),
                                               name: NSScrollView.willStartLiveScrollNotification, object: self)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func liveScrollStarted() { hasBeenScrolled = true }

    override func scrollWheel(with event: NSEvent) {
        hasBeenScrolled = true
        super.scrollWheel(with: event)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        keepTop()
    }

    override func tile() {
        super.tile()
        keepTop()
    }

    private func keepTop() {
        // A table's column titles cover the top of the clip view, so its first row starts below that inset.
        let top = -contentView.contentInsets.top
        guard !hasBeenScrolled, contentView.bounds.origin.y != top else { return }
        contentView.scroll(to: NSPoint(x: contentView.bounds.origin.x, y: top))
        reflectScrolledClipView(contentView)
    }
}

/// Line numbers beside a TextKit 1 text view, drawn only for the visible lines.
final class LineNumberRuler: NSRulerView {
    private weak var textView: NSTextView?
    private let style: RenderStyle
    private var lineStarts: [Int] = [0]
    private let font: NSFont

    init(textView: NSTextView, lineCount: Int, style: RenderStyle) {
        self.textView = textView
        self.style = style
        self.font = style.codeFont().withSize(max(8, style.codeSize - 2))
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        clipsToBounds = true
        computeLineStarts()
        let digits = max(3, String(lineCount).count)
        let sample = String(repeating: "8", count: digits) as NSString
        ruleThickness = ceil(sample.size(withAttributes: [.font: font]).width) + 22
        NotificationCenter.default.addObserver(self, selector: #selector(redraw), name: NSView.boundsDidChangeNotification, object: textView.enclosingScrollView?.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(redraw), name: NSView.frameDidChangeNotification, object: textView)
        setAccessibilityElement(false)
    }

    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func redraw() { needsDisplay = true }

    private func computeLineStarts() {
        guard let string = textView?.string else { return }
        var starts = [0]
        starts.reserveCapacity(string.utf16.count / 30)
        var index = 0
        for unit in string.utf16 {
            index += 1
            if unit == 10 { starts.append(index) }
        }
        lineStarts = starts
    }

    private func lineIndex(for character: Int) -> Int {
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= character { low = mid } else { high = mid - 1 }
        }
        return low
    }

    override var isFlipped: Bool { true }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView, let layout = textView.layoutManager, let container = textView.textContainer else { return }
        let area = rect.intersection(bounds)
        style.theme.paper.setFill()
        area.fill()
        // A hairline between the numbers and the text.
        style.theme.rule.setFill()
        NSRect(x: bounds.maxX - 1, y: area.minY, width: 1, height: area.height).fill()

        // The part of the text view inside the clip view (visibleRect can be empty offscreen).
        let visible = scrollView.map { textView.convert($0.contentView.bounds, from: $0.contentView) } ?? textView.visibleRect
        let glyphRange = layout.glyphRange(forBoundingRect: visible, in: container)
        let charRange = layout.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        var line = lineIndex(for: charRange.location)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: style.theme.muted]
        let inset = textView.textContainerInset.height
        let relative = convert(NSPoint.zero, from: textView).y
        let length = (textView.string as NSString).length
        while line < lineStarts.count {
            let start = lineStarts[line]
            if start > NSMaxRange(charRange) || start > length { break }
            if start == length && line > 0 && start == lineStarts.last { break }
            let glyph = layout.glyphIndexForCharacter(at: min(start, max(length - 1, 0)))
            var fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil, withoutAdditionalLayout: true)
            if start >= length { fragment = layout.extraLineFragmentRect }
            let y = fragment.minY + inset + relative
            let label = "\(line + 1)" as NSString
            let size = label.size(withAttributes: attributes)
            let baselineShift = (fragment.height - size.height) / 2
            label.draw(at: NSPoint(x: ruleThickness - size.width - 11, y: y + max(0, baselineShift)), withAttributes: attributes)
            line += 1
        }
    }
}
