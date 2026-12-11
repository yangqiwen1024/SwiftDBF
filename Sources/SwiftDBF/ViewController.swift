import AppKit
import UniformTypeIdentifiers
import DBFCore

// MARK: - 支持拖拽的根视图

final class DropView: NSView {
    var onDrop: ((URL) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pb = sender.draggingPasteboard
        if let items = pb.readObjects(forClasses: [NSURL.self], options: nil),
           let nsurl = items.first as? NSURL {
            onDrop?(nsurl as URL)
            return true
        }
        return false
    }
}

// MARK: - 主视图控制器

final class ViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {

    private let cellID = NSUserInterfaceItemIdentifier("cell")

    // 状态
    private var table: DBFTable?
    private var rawData: Data?
    private var fileURL: URL?
    private var encoding: DBFEncoding = .gb18030
    private var edits: [Int: [Int: String]] = [:]
    private var isModified = false

    // UI
    private var tableView = NSTableView()
    private var scrollView = NSScrollView()
    private var fileNameLabel = NSTextField(labelWithString: "未打开文件")
    private var encodingPopup = NSPopUpButton()
    private var saveButton = NSButton()
    private var saveCopyButton = NSButton()
    private var exportButton = NSButton()
    private var statusLabel = NSTextField(labelWithString: "")
    private var messageLabel = NSTextField(labelWithString: "")

    // MARK: - 视图构建

    override func loadView() {
        let root = DropView(frame: NSRect(x: 0, y: 0, width: 1100, height: 700))
        root.onDrop = { [weak self] url in self?.load(url: url) }
        self.view = root

        let topBar = buildTopBar()
        let sep1 = makeSeparator()
        let sep2 = makeSeparator()
        let statusBar = buildStatusBar()

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        tableView = NSTableView()
        tableView.delegate = self
        tableView.dataSource = self
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsColumnResizing = true
        tableView.allowsMultipleSelection = false
        tableView.allowsEmptySelection = true
        tableView.rowHeight = 24
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        scrollView.documentView = tableView

        for v in [topBar, sep1, scrollView, sep2, statusBar] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: root.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            topBar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            topBar.heightAnchor.constraint(equalToConstant: 44),

            sep1.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            sep1.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sep1.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            scrollView.topAnchor.constraint(equalTo: sep1.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: sep2.topAnchor),

            sep2.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sep2.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            sep2.bottomAnchor.constraint(equalTo: statusBar.topAnchor),

            statusBar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            statusBar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            statusBar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            statusBar.heightAnchor.constraint(equalToConstant: 28),
        ])

        updateStatusBar()
    }

    private func makeSeparator() -> NSView {
        let box = NSBox()
        box.boxType = .separator
        return box
    }

    private func buildTopBar() -> NSView {
        let openButton = NSButton(title: "打开", target: self, action: #selector(openPanelAction))
        openButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
        openButton.imagePosition = .imageLeading
        openButton.bezelStyle = .rounded

        fileNameLabel = NSTextField(labelWithString: "未打开文件")
        fileNameLabel.font = .boldSystemFont(ofSize: 13)
        fileNameLabel.lineBreakMode = .byTruncatingMiddle
        fileNameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let encLabel = NSTextField(labelWithString: "编码")
        encLabel.textColor = .secondaryLabelColor

        encodingPopup = NSPopUpButton(frame: .zero, pullsDown: false)
        for e in DBFEncoding.allCases { encodingPopup.addItem(withTitle: e.rawValue) }
        encodingPopup.selectItem(withTitle: DBFEncoding.gb18030.rawValue)
        encodingPopup.target = self
        encodingPopup.action = #selector(encodingChanged)

        saveButton = NSButton(title: "保存", target: self, action: #selector(saveAction))
        saveButton.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
        saveButton.imagePosition = .imageLeading
        saveButton.bezelStyle = .rounded

        saveCopyButton = NSButton(title: "另存副本", target: self, action: #selector(saveCopyAction))
        saveCopyButton.image = NSImage(systemSymbolName: "doc.on.doc", accessibilityDescription: nil)
        saveCopyButton.imagePosition = .imageLeading
        saveCopyButton.bezelStyle = .rounded

        exportButton = NSButton(title: "导出 CSV", target: self, action: #selector(exportCSVAction))
        exportButton.image = NSImage(systemSymbolName: "tablecells", accessibilityDescription: nil)
        exportButton.imagePosition = .imageLeading
        exportButton.bezelStyle = .rounded

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [openButton, fileNameLabel, spacer, encLabel, encodingPopup, saveButton, saveCopyButton, exportButton])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func buildStatusBar() -> NSView {
        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor

        messageLabel = NSTextField(labelWithString: "")
        messageLabel.font = .systemFont(ofSize: 11)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.lineBreakMode = .byTruncatingMiddle
        messageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let stack = NSStackView(views: [statusLabel, spacer, messageLabel])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    // MARK: - 加载 / 解析

    func load(url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let parsed = try DBFParser.parse(data: data, encoding: encoding.stringEncoding)
            table = parsed
            rawData = data
            fileURL = url
            edits = [:]
            isModified = false
            reloadTable()
            view.window?.title = "DBF 查看器 — \(url.lastPathComponent)"
            setMessage("已打开 \(url.lastPathComponent)")
        } catch {
            showAlert("无法打开文件：\(error.localizedDescription)", title: "打开失败")
        }
    }

    @objc private func encodingChanged() {
        guard let rawData = rawData else { return }
        let idx = encodingPopup.indexOfSelectedItem
        guard idx >= 0, idx < DBFEncoding.allCases.count else { return }
        let enc = DBFEncoding.allCases[idx]
        encoding = enc
        do {
            table = try DBFParser.parse(data: rawData, encoding: enc.stringEncoding)
            edits = [:]
            isModified = false
            reloadTable()
            setMessage("已按 \(enc.rawValue) 重新解析")
        } catch {
            showAlert("解析失败：\(error.localizedDescription)", title: "错误")
        }
    }

    private func reloadTable() {
        for col in tableView.tableColumns {
            tableView.removeTableColumn(col)
        }
        let rowCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("#"))
        rowCol.title = "#"
        rowCol.width = 48
        rowCol.minWidth = 40
        rowCol.maxWidth = 90
        rowCol.resizingMask = [.autoresizingMask, .userResizingMask]
        tableView.addTableColumn(rowCol)

        if let table = table {
            for (i, f) in table.fields.enumerated() {
                let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("\(i)"))
                c.title = f.name
                c.width = idealWidth(for: f)
                c.minWidth = 50
                c.maxWidth = 1600
                c.resizingMask = [.autoresizingMask, .userResizingMask]
                tableView.addTableColumn(c)
            }
        }
        tableView.reloadData()
        updateStatusBar()
    }

    private func idealWidth(for field: DBFField) -> CGFloat {
        switch field.type {
        case "C": return CGFloat(min(max(field.length, 1), 50) * 8)
        case "N", "F", "D": return 96
        case "L": return 56
        default: return 110
        }
    }

    // MARK: - 取值 / 编辑

    private func field(at col: Int) -> DBFField? {
        guard let table = table, col >= 0, col < table.fields.count else { return nil }
        return table.fields[col]
    }

    private func displayValue(row: Int, col: Int) -> String {
        if let v = edits[row]?[col] { return v }
        guard let table = table, row < table.records.count, col < table.fields.count else { return "" }
        return table.records[row].values[col]
    }

    private func applyEdit(value: String, row: Int, col: Int) {
        guard let table = table, row < table.records.count, col < table.fields.count else { return }
        let original = table.records[row].values[col]
        if value == original {
            edits[row]?.removeValue(forKey: col)
            if edits[row]?.isEmpty == true { edits[row] = nil }
        } else {
            edits[row, default: [:]][col] = value
        }
        isModified = !edits.isEmpty
        updateStatusBar()
    }

    private func discardChanges() {
        edits = [:]
        isModified = false
        updateStatusBar()
    }

    // MARK: - 保存 / 导出

    @objc func saveAction() { _ = save() }

    @discardableResult
    private func save() -> Bool {
        guard let table = table, let rawData = rawData, let target = fileURL else { return false }
        do {
            let newData = try DBFWriter.write(table: table, originalData: rawData, edits: edits, encoding: encoding.stringEncoding)
            try newData.write(to: target, options: .atomic)
            self.rawData = newData
            self.table = try DBFParser.parse(data: newData, encoding: encoding.stringEncoding)
            edits = [:]
            isModified = false
            tableView.reloadData()
            updateStatusBar()
            setMessage("已保存到 \(target.lastPathComponent)")
            return true
        } catch {
            showAlert("保存失败：\(error.localizedDescription)", title: "保存失败")
            return false
        }
    }

    @objc func saveCopyAction() {
        guard table != nil, let window = view.window else { return }
        let panel = NSSavePanel()
        panel.title = "另存副本"
        panel.nameFieldStringValue = (fileURL?.deletingPathExtension().lastPathComponent ?? "未命名") + "-副本.dbf"
        panel.allowedContentTypes = [UTType(filenameExtension: "dbf") ?? .data]
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            self?.writeCopy(to: url)
        }
    }

    private func writeCopy(to url: URL) {
        guard let table = table, let rawData = rawData else { return }
        do {
            let newData = try DBFWriter.write(table: table, originalData: rawData, edits: edits, encoding: encoding.stringEncoding)
            try newData.write(to: url, options: .atomic)
            setMessage("已另存副本到 \(url.path)")
        } catch {
            showAlert("保存失败：\(error.localizedDescription)", title: "保存失败")
        }
    }

    @objc func exportCSVAction() {
        guard table != nil, let window = view.window else { return }
        let panel = NSSavePanel()
        panel.title = "导出 CSV"
        panel.nameFieldStringValue = (fileURL?.deletingPathExtension().lastPathComponent ?? "导出") + ".csv"
        panel.allowedContentTypes = [.commaSeparatedText]

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 160, height: 25), pullsDown: false)
        popup.addItems(withTitles: ["UTF-8", "UTF-8 (BOM)", "GB18030", "GBK"])
        popup.selectItem(at: 0)
        let label = NSTextField(labelWithString: "编码：")
        let stack = NSStackView(views: [label, popup])
        stack.orientation = .horizontal
        stack.spacing = 8
        stack.frame = NSRect(x: 0, y: 0, width: 260, height: 30)
        panel.accessoryView = stack

        panel.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .OK, let url = panel.url, let self = self else { return }
            var enc: String.Encoding = .utf8
            var bom = false
            switch popup.indexOfSelectedItem {
            case 1: enc = .utf8; bom = true
            case 2: enc = DBFEncoding.gb18030.stringEncoding
            case 3: enc = DBFEncoding.gbk.stringEncoding
            default: enc = .utf8; bom = false
            }
            self.writeCSV(to: url, encoding: enc, includeBOM: bom)
        }
    }

    private func writeCSV(to url: URL, encoding: String.Encoding, includeBOM: Bool) {
        guard let table = table,
              let data = CSVExporter.csvData(table: table, edits: edits, encoding: encoding, includeBOM: includeBOM) else {
            showAlert("导出失败：无法编码为所选格式。", title: "导出失败")
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            setMessage("已导出 CSV 到 \(url.path)")
        } catch {
            showAlert("导出失败：\(error.localizedDescription)", title: "导出失败")
        }
    }

    @objc func openPanelAction() {
        guard let window = view.window else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [UTType(filenameExtension: "dbf") ?? .data]
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard resp == .OK, let url = panel.url else { return }
            self?.load(url: url)
        }
    }

    // MARK: - 关闭确认

    func confirmClose() -> Bool {
        guard isModified else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "存在未保存的修改"
        alert.informativeText = "是否保存对当前文件的修改？"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "不保存")
        alert.addButton(withTitle: "取消")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            return save()
        case .alertSecondButtonReturn:
            discardChanges()
            return true
        default:
            return false
        }
    }

    // MARK: - 提示

    private func setMessage(_ text: String, isError: Bool = false) {
        messageLabel.stringValue = text
        messageLabel.textColor = isError ? .systemRed : .secondaryLabelColor
    }

    private func showAlert(_ message: String, title: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        if let window = view.window {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func updateStatusBar() {
        var parts: [String] = []
        if let table = table {
            parts.append("记录：\(table.records.count)")
            parts.append("字段：\(table.fields.count)")
            let deleted = table.records.filter { $0.deleted }.count
            if deleted > 0 { parts.append("删除标记：\(deleted)") }
            if table.hasMemoField { parts.append("含备注字段（不读取）") }
            if table.unsupportedFieldCount > 0 { parts.append("含 \(table.unsupportedFieldCount) 个不支持字段") }
        } else {
            parts.append("未打开文件")
        }
        if isModified { parts.append("● 有未保存修改") }
        statusLabel.stringValue = parts.joined(separator: "　")
        statusLabel.textColor = isModified ? .systemOrange : .secondaryLabelColor

        let hasFile = table != nil
        saveButton.isEnabled = hasFile && isModified
        saveCopyButton.isEnabled = hasFile
        exportButton.isEnabled = hasFile
        encodingPopup.isEnabled = hasFile
    }

    // MARK: - NSTableViewDataSource / Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        table?.records.count ?? 0
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let tableColumn = tableColumn, let table = table else { return nil }
        let col = columnIndex(for: tableColumn.identifier)
        let cell = tableView.makeView(withIdentifier: cellID, owner: self) as? NSTableCellView ?? makeCell()
        guard let tf = cell.textField else { return cell }
        tf.delegate = self

        if col >= 0 {
            let f = table.fields[col]
            let record = table.records[row]
            tf.tag = col
            tf.stringValue = (f.type == "M") ? "(备注字段)" : displayValue(row: row, col: col)
            tf.isEditable = f.isEditable && !record.deleted
            tf.isSelectable = true
            tf.alignment = .left
            tf.font = NSFont.systemFont(ofSize: 13)
            tf.textColor = (record.deleted || !f.isEditable) ? .secondaryLabelColor : .labelColor
        } else {
            tf.tag = -1
            tf.stringValue = "\(row + 1)"
            tf.isEditable = false
            tf.isSelectable = false
            tf.alignment = .right
            tf.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            tf.textColor = .secondaryLabelColor
        }
        return cell
    }

    private func columnIndex(for identifier: NSUserInterfaceItemIdentifier) -> Int {
        if identifier.rawValue == "#" { return -1 }
        return Int(identifier.rawValue) ?? -1
    }

    private func makeCell() -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = cellID
        let tf = NSTextField()
        tf.isBordered = false
        tf.drawsBackground = false
        tf.lineBreakMode = .byTruncatingTail
        tf.usesSingleLineMode = true
        tf.cell?.wraps = false
        tf.cell?.isScrollable = true
        tf.cell?.usesSingleLineMode = true
        tf.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(tf)
        cell.textField = tf
        NSLayoutConstraint.activate([
            tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
            tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    // MARK: - 文本编辑（校验 + 提交）

    func controlTextDidEndEditing(_ obj: Notification) {
        guard let tf = obj.object as? NSTextField else { return }
        let col = tf.tag
        guard col >= 0 else { return }
        let row = tableView.row(for: tf)
        guard row >= 0, let table = table, row < table.records.count else { return }
        applyEdit(value: tf.stringValue, row: row, col: col)
    }

    func control(_ control: NSControl, isValidObject obj: Any?) -> Bool {
        guard let tf = control as? NSTextField else { return true }
        let col = tf.tag
        guard col >= 0, let field = field(at: col) else { return true }
        let value = obj as? String ?? tf.stringValue
        do {
            try DBFWriter.validate(value: value, field: field, encoding: encoding.stringEncoding)
            return true
        } catch {
            setMessage(error.localizedDescription, isError: true)
            NSSound.beep()
            return false
        }
    }
}
