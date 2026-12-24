import AppKit

// MARK: - Shared table styling

@MainActor
enum TableStyling {
    static func configure(_ table: NSTableView, style: RenderStyle) {
        table.backgroundColor = style.theme.paper
        table.gridColor = style.theme.rule
        table.usesAlternatingRowBackgroundColors = false
        table.style = .plain
        table.rowHeight = ceil(style.codeSize * 1.75)
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.allowsColumnReordering = false
        table.allowsMultipleSelection = true
        table.columnAutoresizingStyle = .noColumnAutoresizing
        table.selectionHighlightStyle = .regular
    }

    static func scroll(_ table: NSTableView, style: RenderStyle) -> NSScrollView {
        let scroll = PreviewScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.backgroundColor = style.theme.paper
        return scroll
    }

    /// A reusable cell whose text is inset from the grid lines.
    static func paddedCell(_ id: NSUserInterfaceItemIdentifier, in table: NSTableView) -> NSTableCellView {
        if let reused = table.makeView(withIdentifier: id, owner: nil) as? NSTableCellView { return reused }
        let cell = NSTableCellView()
        cell.identifier = id
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    static func label(_ identifier: NSUserInterfaceItemIdentifier, in table: NSTableView) -> NSTextField {
        if let reused = table.makeView(withIdentifier: identifier, owner: nil) as? NSTextField { return reused }
        let field = NSTextField(labelWithString: "")
        field.identifier = identifier
        field.lineBreakMode = .byTruncatingTail
        field.cell?.truncatesLastVisibleLine = true
        field.allowsDefaultTighteningForTruncation = false
        return field
    }
}

/// Header cells in the app's type: Red Hat Text Medium on the paper, an ink rule beneath.
final class PaperHeaderCell: NSTableHeaderCell {
    var style: RenderStyle?

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        guard let style else { return super.draw(withFrame: cellFrame, in: controlView) }
        style.theme.paper.setFill()
        cellFrame.fill()
        style.theme.ink.setFill()
        NSRect(x: cellFrame.minX, y: cellFrame.maxY - 1, width: cellFrame.width, height: 1).fill()
        style.theme.rule.setFill()
        NSRect(x: cellFrame.maxX - 1, y: cellFrame.minY + 5, width: 1, height: cellFrame.height - 10).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: Fonts.reading(size: max(10, style.codeSize - 1), weight: .medium),
            .foregroundColor: style.theme.ink,
        ]
        let text = stringValue as NSString
        let size = text.size(withAttributes: attributes)
        let x: CGFloat = alignment == .right ? cellFrame.maxX - size.width - 10 : cellFrame.minX + 8
        text.draw(in: NSRect(x: x, y: cellFrame.midY - size.height / 2, width: cellFrame.width - 16, height: size.height), withAttributes: attributes)
    }
}

// MARK: - Data tree

/// A JSON, YAML, TOML, XML or plist document as an outline: keys on the left, values on the right.
@MainActor
final class DataTreeController: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let root: DataNode
    let style: RenderStyle
    let outline = NSOutlineView()
    private let keyColumn = NSUserInterfaceItemIdentifier("key")
    private let valueColumn = NSUserInterfaceItemIdentifier("value")

    init(root: DataNode, style: RenderStyle) {
        self.root = root
        self.style = style
        super.init()
    }

    func makeView() -> NSScrollView {
        TableStyling.configure(outline, style: style)
        outline.indentationPerLevel = 14
        outline.autoresizesOutlineColumn = false
        let key = NSTableColumn(identifier: keyColumn)
        key.title = "Key"
        key.width = 240
        key.minWidth = 80
        let value = NSTableColumn(identifier: valueColumn)
        value.title = "Value"
        value.width = 520
        value.minWidth = 80
        for column in [key, value] {
            let cell = PaperHeaderCell(textCell: column.title)
            cell.style = style
            column.headerCell = cell
            outline.addTableColumn(column)
        }
        outline.outlineTableColumn = key
        outline.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Document tree")
        outline.reloadData()
        // Open the first two levels.
        for child in rootItems { outline.expandItem(child, expandChildren: false) }
        if rootItems.count == 1, let only = rootItems.first {
            for child in only.children.prefix(50) where child.isContainer && child.children.count < 40 { outline.expandItem(child) }
        }
        let scroll = TableStyling.scroll(outline, style: style)
        return scroll
    }

    private var rootItems: [DataNode] { root.isContainer && root.key == nil && root.kind != .element ? root.children : [root] }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? DataNode else { return rootItems.count }
        return node.children.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? DataNode else { return rootItems[index] }
        return node.children[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? DataNode).map { !$0.children.isEmpty } ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? DataNode, let column = tableColumn else { return nil }
        let field = TableStyling.label(column.identifier, in: outlineView)
        field.font = style.codeFont()
        if column.identifier == keyColumn {
            let isIndex = outlineView.parent(forItem: node).map { ($0 as? DataNode)?.kind == .array } ?? (root.kind == .array)
            field.stringValue = node.key ?? root.kind.rawValue
            field.textColor = isIndex ? style.theme.muted : (node.kind == .attribute ? style.theme.color(for: .attribute) : style.theme.color(for: .attributeName))
            field.font = isIndex ? style.codeFont() : style.codeFont(.medium)
        } else {
            field.stringValue = node.summary.replacingOccurrences(of: "\n", with: "⏎ ")
            field.toolTip = node.isContainer ? nil : node.value
            switch node.kind {
            case .object, .array: field.textColor = style.theme.muted; field.font = style.codeFont(.italic)
            case .element: field.textColor = node.value != nil ? style.theme.ink : style.theme.muted
            case .string, .text, .attribute: field.textColor = style.theme.color(for: .string)
            case .number, .date, .data: field.textColor = style.theme.color(for: .number)
            case .bool, .null: field.textColor = style.theme.color(for: .keyword)
            }
        }
        field.setAccessibilityLabel(column.identifier == keyColumn ? "Key \(field.stringValue)" : "Value \(field.stringValue)")
        return field
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat { outlineView.rowHeight }
}

// MARK: - CSV table

/// A delimited table: a frozen header row, a row-number column, rows decoded only when shown.
@MainActor
final class CSVTableController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let table: CSVTable
    let style: RenderStyle
    let tableView = NSTableView()
    private var rows = 0
    private var indexing: Task<Void, Never>?
    private let numberColumn = NSUserInterfaceItemIdentifier("#")

    init(table: CSVTable, style: RenderStyle) {
        self.table = table
        self.style = style
        super.init()
    }

    func makeView() -> NSScrollView {
        TableStyling.configure(tableView, style: style)
        tableView.gridStyleMask = [.solidVerticalGridLineMask]
        let number = NSTableColumn(identifier: numberColumn)
        number.title = ""
        number.width = max(44, CGFloat(String(table.rowCount * 10).count) * style.codeSize * 0.7 + 18)
        number.minWidth = 36
        add(number, alignment: .right)
        let sample = (0..<min(table.rowCount, 200)).map { table.row($0) }
        let measure: [NSAttributedString.Key: Any] = [.font: style.codeFont()]
        for (index, title) in table.header.enumerated() {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("c\(index)"))
            column.title = title
            var widest = (title as NSString).size(withAttributes: [.font: Fonts.reading(size: style.codeSize, weight: .medium)]).width
            for row in sample where index < row.count {
                widest = max(widest, (row[index] as NSString).size(withAttributes: measure).width)
            }
            column.width = min(max(widest + 24, 60), 360)
            column.minWidth = 40
            let numeric = sample.prefix(50).allSatisfy { index >= $0.count || $0[index].isEmpty || Double($0[index].replacingOccurrences(of: ",", with: ".")) != nil }
            add(column, alignment: numeric && !sample.isEmpty ? .right : .left)
        }
        rows = table.rowCount
        tableView.dataSource = self
        tableView.delegate = self
        tableView.setAccessibilityLabel("Table, \(table.header.count) columns")
        tableView.reloadData()
        continueIndexing()
        return TableStyling.scroll(tableView, style: style)
    }

    private func add(_ column: NSTableColumn, alignment: NSTextAlignment) {
        let cell = PaperHeaderCell(textCell: column.title)
        cell.style = style
        cell.alignment = alignment
        column.headerCell = cell
        tableView.addTableColumn(column)
    }

    /// Indexes the rest of the file in the background, adding rows as they are found.
    private func continueIndexing() {
        guard !table.isComplete else { return }
        let table = self.table
        indexing = Task { [weak self] in
            while !Task.isCancelled {
                let done = await Task.detached(priority: .utility) { table.indexMore(rows: 50_000) }.value
                guard let self else { return }
                let count = table.rowCount
                let added = IndexSet(integersIn: self.rows..<count)
                self.rows = count
                self.tableView.insertRows(at: added, withAnimation: [])
                if done { return }
            }
        }
    }

    func stop() { indexing?.cancel() }

    func numberOfRows(in tableView: NSTableView) -> Int { rows }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let column = tableColumn else { return nil }
        let cell = paddedCell(column.identifier)
        guard let field = cell.textField else { return cell }
        field.font = style.codeFont()
        field.alignment = column.headerCell.alignment
        if column.identifier == numberColumn {
            field.stringValue = "\(row + 1)"
            field.textColor = style.theme.muted
            field.alignment = .right
            return cell
        }
        let index = Int(column.identifier.rawValue.dropFirst()) ?? 0
        let cells = table.row(row)
        field.stringValue = index < cells.count ? cells[index].replacingOccurrences(of: "\n", with: " ⏎ ") : ""
        field.textColor = style.theme.ink
        field.toolTip = field.stringValue.count > 40 ? field.stringValue : nil
        return cell
    }

    /// A reusable cell whose text is inset from the grid lines.
    private func paddedCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        if let reused = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView { return reused }
        let cell = NSTableCellView()
        cell.identifier = id
        let field = NSTextField(labelWithString: "")
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = StripedRowView()
        view.stripe = row % 2 == 1 ? style.theme.well.withAlphaComponent(0.6) : nil
        return view
    }
}

final class StripedRowView: NSTableRowView {
    var stripe: NSColor?
    override func drawBackground(in dirtyRect: NSRect) {
        if let stripe {
            stripe.setFill()
            bounds.fill()
        }
    }

    override func drawSelection(in dirtyRect: NSRect) {
        PP.Ink.selection.setFill()
        bounds.fill()
    }
}

// MARK: - Archive

/// An archive's contents as folders and files, with sizes and dates.
@MainActor
final class ArchiveController: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let items: [ArchiveFolder]
    let style: RenderStyle
    let outline = NSOutlineView()
    private let dates: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("yMMMdjmm")
        return f
    }()

    init(items: [ArchiveFolder], style: RenderStyle) {
        self.items = items
        self.style = style
        super.init()
    }

    func makeView() -> NSScrollView {
        TableStyling.configure(outline, style: style)
        outline.indentationPerLevel = 16
        let specs: [(String, String, CGFloat, NSTextAlignment)] = [("name", "Name", 340, .left), ("size", "Size", 100, .right), ("date", "Modified", 190, .left)]
        for (id, title, width, alignment) in specs {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.title = title
            column.width = width
            column.minWidth = 60
            let cell = PaperHeaderCell(textCell: title)
            cell.style = style
            cell.alignment = alignment
            column.headerCell = cell
            outline.addTableColumn(column)
        }
        outline.outlineTableColumn = outline.tableColumns[0]
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Archive contents")
        outline.reloadData()
        // A single top folder (the usual case) opens.
        if items.count == 1 { outline.expandItem(items[0]) }
        return TableStyling.scroll(outline, style: style)
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? ArchiveFolder)?.children.count ?? items.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? ArchiveFolder)?.children[index] ?? items[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? ArchiveFolder).map { !$0.children.isEmpty } ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? ArchiveFolder, let column = tableColumn else { return nil }
        switch column.identifier.rawValue {
        case "name":
            let id = NSUserInterfaceItemIdentifier("nameCell")
            let cell = (outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView) ?? makeNameCell(id)
            let encrypted = node.entry?.isEncrypted == true
            cell.imageView?.image = (encrypted ? Glyph.lock : node.isDirectory ? Glyph.folder : Glyph.file)
                .image(size: 14, colour: encrypted ? style.theme.accent : node.isDirectory ? style.theme.ink : style.theme.muted)
            var name = node.name
            if let target = node.entry?.linkTarget { name += "  →  " + target }
            cell.textField?.stringValue = name
            cell.textField?.font = node.isDirectory ? style.codeFont(.medium) : style.codeFont()
            cell.textField?.textColor = style.theme.ink
            cell.setAccessibilityLabel("\(node.isDirectory ? "Folder" : "File") \(node.name)\(encrypted ? ", encrypted" : "")")
            return cell
        case "size":
            let cell = TableStyling.paddedCell(column.identifier, in: outlineView)
            guard let field = cell.textField else { return cell }
            field.font = style.codeFont()
            field.alignment = .right
            field.textColor = node.isDirectory ? style.theme.muted : style.theme.ink
            field.stringValue = (node.isDirectory ? node.children.isEmpty : node.entry?.size == nil) ? "" : ByteCount.string(node.size)
            return cell
        default:
            let cell = TableStyling.paddedCell(column.identifier, in: outlineView)
            guard let field = cell.textField else { return cell }
            field.font = style.codeFont()
            field.textColor = style.theme.muted
            field.stringValue = node.latestModified.map { dates.string(from: $0) } ?? ""
            return cell
        }
    }

    private func makeNameCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let image = NSImageView()
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingMiddle
        for v in [image, text] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(v)
        }
        cell.imageView = image
        cell.textField = text
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 14),
            image.heightAnchor.constraint(equalToConstant: 14),
            text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 7),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}
