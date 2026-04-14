import AppKit

struct SelectiveInsertOption {
    let shortcutID: UUID
    let label: String
    let text: String
}

enum SelectiveInsertOptionBuilder {
    static func build(from items: [ShortcutItem]) -> [SelectiveInsertOption] {
        items.compactMap { item in
            guard item.enabled else { return nil }
            guard item.actionType == .text else { return nil }
            let text = item.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }

            let comment = item.comment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !comment.isEmpty else { return nil }
            return SelectiveInsertOption(shortcutID: item.id, label: comment, text: text)
        }
    }
}

final class SelectiveInsertPicker: NSObject {
    private var panel: SelectiveInsertPanel?
    private var contentController: SelectiveInsertListViewController?
    private var completion: ((SelectiveInsertOption?) -> Void)?

    func present(options: [SelectiveInsertOption], completion: @escaping (SelectiveInsertOption?) -> Void) {
        dismiss(notify: false)

        self.completion = completion
        let controller = SelectiveInsertListViewController(options: options)
        controller.onChoose = { [weak self] option in
            self?.dismiss(with: option)
        }
        controller.onCancel = { [weak self] in
            self?.dismiss(with: nil)
        }
        self.contentController = controller

        let frame = panelFrame(for: options.count)
        let panel = SelectiveInsertPanel(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = true
        panel.backgroundColor = .windowBackgroundColor
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace]
        panel.contentViewController = controller
        panel.setContentSize(frame.size)
        panel.center()
        self.panel = panel

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        controller.focus()
    }

    private func panelFrame(for optionCount: Int) -> NSRect {
        let width: CGFloat = 420
        let rowHeight: CGFloat = 30
        let visibleRows = max(1, min(optionCount, 8))
        let height = CGFloat(visibleRows) * rowHeight + 24
        return NSRect(x: 0, y: 0, width: width, height: height)
    }

    private func dismiss(with option: SelectiveInsertOption?) {
        let callback = completion
        dismiss(notify: false)
        callback?(option)
    }

    private func dismiss(notify: Bool) {
        let wasShown = panel != nil
        panel?.orderOut(nil)
        panel = nil
        contentController = nil
        if notify, wasShown {
            completion?(nil)
        }
        completion = nil
    }
}

private final class SelectiveInsertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class SelectiveInsertListViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    var onChoose: ((SelectiveInsertOption) -> Void)?
    var onCancel: (() -> Void)?

    private let options: [SelectiveInsertOption]
    private let tableView = SelectiveInsertTableView()
    private let optionColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("OptionColumn"))

    init(options: [SelectiveInsertOption]) {
        self.options = options
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 260))
        root.wantsLayer = true
        root.layer?.cornerRadius = 8
        root.layer?.borderWidth = 1
        root.layer?.borderColor = NSColor.separatorColor.cgColor
        root.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        let scrollView = NSScrollView(frame: root.bounds.insetBy(dx: 8, dy: 8))
        scrollView.autoresizingMask = [.width, .height]
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        tableView.frame = scrollView.bounds
        tableView.autoresizingMask = [.width, .height]
        tableView.headerView = nil
        tableView.rowHeight = 30
        tableView.selectionHighlightStyle = .regular
        tableView.target = self
        tableView.action = #selector(confirmByClick)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.onConfirm = { [weak self] in
            self?.confirmCurrentSelection()
        }
        tableView.onCancel = { [weak self] in
            self?.onCancel?()
        }

        optionColumn.width = 380
        optionColumn.resizingMask = .autoresizingMask
        tableView.addTableColumn(optionColumn)
        tableView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle

        scrollView.documentView = tableView
        root.addSubview(scrollView)

        view = root
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let width = max(100, tableView.bounds.width - 2)
        if abs(optionColumn.width - width) > 0.5 {
            optionColumn.width = width
        }
    }

    func focus() {
        guard !options.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            self.tableView.scrollRowToVisible(0)
            self.view.window?.makeFirstResponder(self.tableView)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        options.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0 && row < options.count else { return nil }
        let identifier = NSUserInterfaceItemIdentifier("SelectiveInsertOptionCell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView ?? makeCell(identifier: identifier)
        cell.textField?.stringValue = options[row].label
        return cell
    }

    @objc private func confirmByClick() {
        confirmCurrentSelection()
    }

    private func confirmCurrentSelection() {
        let row = tableView.selectedRow
        guard row >= 0 && row < options.count else {
            NSSound.beep()
            return
        }
        onChoose?(options[row])
    }

    private func makeCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = identifier

        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingTail
        label.font = NSFont.systemFont(ofSize: 13)

        cell.addSubview(label)
        cell.textField = label

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }
}

private final class SelectiveInsertTableView: NSTableView {
    var onConfirm: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76:
            onConfirm?()
        case 53:
            onCancel?()
        default:
            super.keyDown(with: event)
        }
    }
}
