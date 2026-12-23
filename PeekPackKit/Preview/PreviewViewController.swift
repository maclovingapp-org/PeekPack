import AppKit

/// The preview of one file: a quiet header (name, facts, view switch) above the content.
/// The Quick Look extensions and the app's proof area both use it, so they look the same.
@MainActor
public final class PreviewViewController: NSViewController {
    private let header = PreviewHeaderView()
    private let content = NSView()
    private var model: PreviewModel?
    private var currentMode = 0
    /// Controllers that back the current content (kept alive while it is shown).
    private var helpers: [AnyObject] = []
    private var contentBelowHeader: NSLayoutConstraint?
    private var contentAtTop: NSLayoutConstraint?

    /// Specimen cards show the content without the header.
    public var showsHeader = true {
        didSet {
            _ = view
            header.isHidden = !showsHeader
            contentBelowHeader?.isActive = showsHeader
            contentAtTop?.isActive = !showsHeader
        }
    }

    public override init(nibName: NSNib.Name?, bundle: Bundle?) { super.init(nibName: nil, bundle: nil) }
    public convenience init() { self.init(nibName: nil, bundle: nil) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    public override func loadView() {
        let root = PaperView()
        header.translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(header)
        root.addSubview(content)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor),
            header.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        header.onSelectMode = { [weak self] index in self?.show(mode: index) }
        contentBelowHeader = content.topAnchor.constraint(equalTo: header.bottomAnchor)
        contentAtTop = content.topAnchor.constraint(equalTo: root.topAnchor)
        contentBelowHeader?.isActive = true
        view = root
        view.setAccessibilityElement(false)
    }

    /// Loads and shows a file. Returns the model so callers can see whether the type is off.
    @discardableResult
    public func load(_ url: URL, settings: PeekSettings, ignoreDisabled: Bool = false) async -> PreviewModel {
        let model = await Task.detached(priority: .userInitiated) {
            PreviewLoader.load(url, settings: settings, ignoreDisabled: ignoreDisabled)
        }.value
        show(model)
        return model
    }

    public func show(_ model: PreviewModel) {
        _ = view
        self.model = model
        (view as? PaperView)?.paper = model.style.theme.paper
        header.configure(model)
        show(mode: model.initialMode)
    }

    public func show(mode index: Int) {
        guard let model, model.modes.indices.contains(index) else { return }
        for helper in helpers { (helper as? CSVTableController)?.stop() }
        helpers.removeAll()
        currentMode = index
        header.select(index)
        content.subviews.forEach { $0.removeFromSuperview() }
        let body = makeView(for: model.modes[index].body, style: model.style)
        body.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(body)
        NSLayoutConstraint.activate([
            body.topAnchor.constraint(equalTo: content.topAnchor),
            body.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            body.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            body.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
    }

    private func makeView(for body: PreviewModel.Body, style: RenderStyle) -> NSView {
        switch body {
        case let .code(text, lineCount):
            return TextViews.code(text, lineCount: lineCount, style: style)
        case let .rich(text):
            return TextViews.rich(text, style: style)
        case let .tree(root):
            let controller = DataTreeController(root: root, style: style)
            helpers.append(controller)
            return controller.makeView()
        case let .table(table):
            let controller = CSVTableController(table: table, style: style)
            helpers.append(controller)
            return controller.makeView()
        case let .archive(_, items):
            if items.isEmpty { return MessageView(title: "This archive is empty", detail: "It has no files in it.", style: style) }
            let controller = ArchiveController(items: items, style: style)
            helpers.append(controller)
            return controller.makeView()
        case let .message(title, detail):
            return MessageView(title: title, detail: detail, style: style)
        }
    }

    public var currentModel: PreviewModel? { model }

    /// ⌘1, ⌘2 switch views; ⌘F finds in text.
    public override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), let chars = event.charactersIgnoringModifiers, let digit = Int(chars), digit >= 1,
           let model, digit <= model.modes.count {
            show(mode: digit - 1)
            return
        }
        super.keyDown(with: event)
    }
}

/// A view that fills with the preview's paper colour.
final class PaperView: NSView {
    var paper: NSColor = PP.Ink.paper { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        paper.setFill()
        dirtyRect.fill()
    }
}

/// The strip above a preview: file name and facts on the left, the view switch on the right,
/// and a notice line when the file was cut short or has an error.
final class PreviewHeaderView: NSView {
    var onSelectMode: ((Int) -> Void)?
    private let name = NSTextField(labelWithString: "")
    private let facts = NSTextField(labelWithString: "")
    private let tabs = NSStackView()
    private let notice = NoticeView()
    private var style: RenderStyle?
    private var noticeHeight: NSLayoutConstraint!

    override init(frame: NSRect) {
        super.init(frame: frame)
        for v in [name, facts, tabs, notice] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        name.lineBreakMode = .byTruncatingMiddle
        facts.lineBreakMode = .byTruncatingTail
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        facts.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tabs.orientation = .horizontal
        tabs.spacing = 2
        tabs.setContentHuggingPriority(.required, for: .horizontal)
        tabs.setAccessibilityRole(.tabGroup)
        tabs.setAccessibilityLabel("View")
        noticeHeight = notice.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            name.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            name.trailingAnchor.constraint(lessThanOrEqualTo: tabs.leadingAnchor, constant: -12),
            facts.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 1),
            facts.leadingAnchor.constraint(equalTo: name.leadingAnchor),
            facts.trailingAnchor.constraint(lessThanOrEqualTo: tabs.leadingAnchor, constant: -12),
            tabs.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            tabs.centerYAnchor.constraint(equalTo: topAnchor, constant: 24),
            notice.topAnchor.constraint(equalTo: topAnchor, constant: 48),
            notice.leadingAnchor.constraint(equalTo: leadingAnchor),
            notice.trailingAnchor.constraint(equalTo: trailingAnchor),
            noticeHeight,
            bottomAnchor.constraint(equalTo: notice.bottomAnchor, constant: 1),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }

    func configure(_ model: PreviewModel) {
        style = model.style
        let theme = model.style.theme
        name.stringValue = model.fileName
        name.font = Fonts.reading(size: 13, weight: .medium)
        name.textColor = theme.ink
        facts.stringValue = model.facts.joined(separator: "  ·  ")
        facts.font = Fonts.code(.redHatMono, size: 10)
        facts.textColor = theme.muted
        facts.setAccessibilityLabel(model.facts.joined(separator: ", "))
        tabs.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if model.modes.count > 1 {
            for (index, mode) in model.modes.enumerated() {
                let tab = ModeTab(title: mode.title, index: index, theme: theme)
                tab.target = self
                tab.action = #selector(tabClicked(_:))
                tab.toolTip = "\(mode.title) (⌘\(index + 1))"
                tabs.addArrangedSubview(tab)
            }
        }
        if let text = model.notice {
            notice.configure(text: text, problem: model.noticeIsProblem, theme: theme)
            notice.isHidden = false
            let width = max(bounds.width, 400) - 40
            let height = (text as NSString).boundingRect(with: NSSize(width: width, height: 200), options: [.usesLineFragmentOrigin],
                                                         attributes: [.font: Fonts.reading(size: 11)]).height
            noticeHeight.constant = ceil(height) + 12
        } else {
            notice.isHidden = true
            noticeHeight.constant = 0
        }
        needsDisplay = true
    }

    func select(_ index: Int) {
        for case let tab as ModeTab in tabs.arrangedSubviews { tab.isActive = tab.index == index }
    }

    @objc private func tabClicked(_ sender: ModeTab) { onSelectMode?(sender.index) }

    override func draw(_ dirtyRect: NSRect) {
        guard let theme = style?.theme else { return }
        theme.paper.setFill()
        bounds.fill()
        theme.rule.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
    }
}

/// One view switch: the title in Red Hat Text, a 2-point accent underline when active.
final class ModeTab: NSButton {
    let index: Int
    private let theme: SyntaxTheme
    var isActive = false { didSet { needsDisplay = true; setAccessibilityValue(isActive ? "selected" : "") } }

    init(title: String, index: Int, theme: SyntaxTheme) {
        self.index = index
        self.theme = theme
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        setButtonType(.momentaryChange)
        focusRingType = .exterior
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private var font12: NSFont { Fonts.reading(size: 12, weight: isActive ? .medium : .regular) }

    override var intrinsicContentSize: NSSize {
        let size = (title as NSString).size(withAttributes: [.font: Fonts.reading(size: 12, weight: .medium)])
        return NSSize(width: ceil(size.width) + 20, height: 28)
    }

    override func draw(_ dirtyRect: NSRect) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font12, .foregroundColor: isActive ? theme.ink : theme.muted]
        let size = (title as NSString).size(withAttributes: attributes)
        (title as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2 - 1), withAttributes: attributes)
        if isActive {
            theme.accent.setFill()
            NSRect(x: 8, y: isFlipped ? bounds.height - 3 : 1, width: bounds.width - 16, height: PP.Stroke.focus).fill()
        }
    }

    override var isFlipped: Bool { true }
}

final class NoticeView: NSView {
    private let label = NSTextField(wrappingLabelWithString: "")
    private var problem = false
    private var theme: SyntaxTheme?

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func configure(text: String, problem: Bool, theme: SyntaxTheme) {
        self.problem = problem
        self.theme = theme
        label.stringValue = text
        label.font = Fonts.reading(size: 11)
        label.textColor = problem ? theme.color(for: .deleted) : theme.muted
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(text)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let theme else { return }
        theme.well.setFill()
        bounds.fill()
        (problem ? theme.color(for: .deleted) ?? theme.accent : theme.rule).setFill()
        NSRect(x: 0, y: 0, width: 3, height: bounds.height).fill()
    }
}

/// An explanation in place of content: left-aligned, a glyph, a title and one or two sentences.
final class MessageView: NSView {
    init(title: String, detail: String, style: RenderStyle) {
        super.init(frame: .zero)
        let theme = style.theme
        let glyph = NSImageView(image: Glyph.page.image(size: 28, colour: theme.muted))
        let heading = NSTextField(wrappingLabelWithString: title)
        heading.font = Fonts.display(size: 18, weight: .bold)
        heading.textColor = theme.ink
        let body = NSTextField(wrappingLabelWithString: detail)
        body.font = Fonts.reading(size: 13)
        body.textColor = theme.muted
        let stack = NSStackView(views: [glyph, heading, body])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.setCustomSpacing(14, after: glyph)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
            body.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
            heading.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(title). \(detail)")
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

