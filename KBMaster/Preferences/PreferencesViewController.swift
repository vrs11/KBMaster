import AppKit

final class PreferencesViewController: NSViewController {
    private let config = ConfigStore.shared
    private let permissions = PermissionsChecker()
    private let launchAgent = LaunchAgentManager()
    private var suppressReload = false

    private let enabledCheckbox = NSButton(checkboxWithTitle: "Enable", target: nil, action: nil)
    private let launchAtLoginCheckbox = NSButton(checkboxWithTitle: "Start at Login", target: nil, action: nil)
    private let selectiveInsertLabel = NSTextField(labelWithString: "Selective Insert")
    private let selectiveInsertHotkeyRecorder = HotkeyRecorderView(frame: .zero)

    private let addFolderButton = NSButton(title: "Add Folder", target: nil, action: nil)
    private let addShortcutButton = NSButton(title: "Add Shortcut", target: nil, action: nil)
    private let moveShortcutButton = NSButton(title: "Move Selected…", target: nil, action: nil)

    private let shortcutsScrollView = NSScrollView()
    private let outlineView = ShortcutOutlineView()
    private let emptyLabel = NSTextField(labelWithString: "No shortcuts yet. Click Add Folder or Add Shortcut.")

    private let accessibilityStatusLabel = NSTextField(labelWithString: "")
    private let accessibilityButton = NSButton(title: "Request Accessibility", target: nil, action: nil)
    private let accessibilityOpenButton = NSButton(title: "Open Accessibility Settings", target: nil, action: nil)

    private let inputMonitoringStatusLabel = NSTextField(labelWithString: "")
    private let inputMonitoringButton = NSButton(title: "Request Input Monitoring", target: nil, action: nil)
    private let inputMonitoringOpenButton = NSButton(title: "Open Input Monitoring Settings", target: nil, action: nil)
    private let rdpTipLabel = NSTextField(labelWithString: "Tip: For Microsoft Remote Desktop, set Keyboard Mode to Unicode for reliable typing.")

    private var rootNodes: [ShortcutTreeNode] = []
    private var folderLookup: [UUID: ShortcutFolder] = [:]
    private var pendingSelection: SelectionTarget?
    private var collapsedFolderIDs: Set<UUID> = []
    private let collapsedFoldersKey = "preferences.collapsedFolderIDs"
    private let shortcutColumnPadding: CGFloat = 6

    override func loadView() {
        view = NSView()
        view.translatesAutoresizingMaskIntoConstraints = false

        loadCollapsedFolderState()

        let contentStack = NSStackView()
        contentStack.orientation = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        enabledCheckbox.target = self
        enabledCheckbox.action = #selector(toggleEnabled)

        launchAtLoginCheckbox.target = self
        launchAtLoginCheckbox.action = #selector(toggleLaunchAtLogin)

        let shortcutsLabel = NSTextField(labelWithString: "Shortcuts")
        shortcutsLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)

        selectiveInsertLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        selectiveInsertHotkeyRecorder.translatesAutoresizingMaskIntoConstraints = false
        selectiveInsertHotkeyRecorder.requiresDoubleClickToRecord = true
        selectiveInsertHotkeyRecorder.heightAnchor.constraint(equalToConstant: 28).isActive = true
        selectiveInsertHotkeyRecorder.widthAnchor.constraint(equalToConstant: 170).isActive = true
        selectiveInsertHotkeyRecorder.onChange = { [weak self] hotkey in
            self?.config.selectiveInsertHotkey = hotkey
        }

        let selectiveInsertRow = NSStackView(views: [selectiveInsertLabel, selectiveInsertHotkeyRecorder])
        selectiveInsertRow.orientation = .horizontal
        selectiveInsertRow.spacing = 8
        selectiveInsertRow.alignment = .centerY

        addFolderButton.target = self
        addFolderButton.action = #selector(addFolder)

        addShortcutButton.target = self
        addShortcutButton.action = #selector(addShortcut)

        moveShortcutButton.target = self
        moveShortcutButton.action = #selector(moveSelectedShortcut)

        let actionsStack = NSStackView(views: [addFolderButton, addShortcutButton, moveShortcutButton])
        actionsStack.orientation = .horizontal
        actionsStack.spacing = 8
        actionsStack.alignment = .centerY

        let shortcutsHeader = NSStackView(views: [shortcutsLabel, actionsStack])
        shortcutsHeader.orientation = .horizontal
        shortcutsHeader.distribution = .equalSpacing
        shortcutsHeader.alignment = .centerY

        let shortcutsColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ShortcutColumn"))
        shortcutsColumn.title = "Shortcuts"
        outlineView.addTableColumn(shortcutsColumn)
        outlineView.outlineTableColumn = shortcutsColumn
        outlineView.headerView = nil
        outlineView.rowSizeStyle = .custom
        outlineView.selectionHighlightStyle = .regular
        outlineView.indentationPerLevel = 22
        outlineView.allowsMultipleSelection = true
        outlineView.columnAutoresizingStyle = .noColumnAutoresizing
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.shouldBypassRowSelection = { [weak self] view in
            self?.isInteractiveControlView(view) ?? false
        }
        shortcutsColumn.resizingMask = []

        shortcutsScrollView.borderType = .bezelBorder
        shortcutsScrollView.hasVerticalScroller = true
        shortcutsScrollView.hasHorizontalScroller = true
        shortcutsScrollView.autohidesScrollers = true
        shortcutsScrollView.documentView = outlineView
        shortcutsScrollView.translatesAutoresizingMaskIntoConstraints = false
        shortcutsScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 220).isActive = true
        shortcutsScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        shortcutsScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.isHidden = true

        accessibilityButton.target = self
        accessibilityButton.action = #selector(requestAccessibility)
        accessibilityOpenButton.target = self
        accessibilityOpenButton.action = #selector(openAccessibilitySettings)

        inputMonitoringButton.target = self
        inputMonitoringButton.action = #selector(requestInputMonitoring)
        inputMonitoringOpenButton.target = self
        inputMonitoringOpenButton.action = #selector(openInputMonitoringSettings)

        let permissionsStack = NSStackView()
        permissionsStack.orientation = .vertical
        permissionsStack.spacing = 8

        let accessibilityRow = NSStackView(views: [accessibilityStatusLabel, accessibilityButton, accessibilityOpenButton])
        accessibilityRow.orientation = .horizontal
        accessibilityRow.spacing = 8
        accessibilityRow.alignment = .centerY

        let inputMonitoringRow = NSStackView(views: [inputMonitoringStatusLabel, inputMonitoringButton, inputMonitoringOpenButton])
        inputMonitoringRow.orientation = .horizontal
        inputMonitoringRow.spacing = 8
        inputMonitoringRow.alignment = .centerY

        permissionsStack.addArrangedSubview(accessibilityRow)
        permissionsStack.addArrangedSubview(inputMonitoringRow)

        contentStack.addArrangedSubview(enabledCheckbox)
        contentStack.addArrangedSubview(selectiveInsertRow)
        contentStack.addArrangedSubview(shortcutsHeader)
        contentStack.addArrangedSubview(shortcutsScrollView)
        contentStack.addArrangedSubview(emptyLabel)
        contentStack.addArrangedSubview(launchAtLoginCheckbox)
        contentStack.addArrangedSubview(permissionsStack)
        rdpTipLabel.textColor = .secondaryLabelColor
        rdpTipLabel.font = NSFont.systemFont(ofSize: 11)
        rdpTipLabel.lineBreakMode = .byWordWrapping
        contentStack.addArrangedSubview(rdpTipLabel)

        view.addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            contentStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -16)
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        reloadFromConfig()
        NotificationCenter.default.addObserver(self, selector: #selector(reloadFromConfig), name: ConfigStore.configDidChange, object: nil)
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        syncShortcutColumnWidth()
    }

    @objc private func reloadFromConfig() {
        if suppressReload { return }
        enabledCheckbox.state = config.enabled ? .on : .off
        launchAtLoginCheckbox.state = config.launchAtLogin ? .on : .off
        selectiveInsertHotkeyRecorder.hotkey = config.selectiveInsertHotkey
        reloadShortcutTree()
        updatePermissionStatus()
        updateActionButtons()
    }

    private func reloadShortcutTree() {
        let selectedBeforeReload = pendingSelection ?? currentSelectionTarget()

        rootNodes = buildTreeNodes()
        outlineView.reloadData()
        syncShortcutColumnWidth()
        applyCollapsedFolderState()
        restoreSelection(selectedBeforeReload)
        pendingSelection = nil

        emptyLabel.isHidden = !rootNodes.isEmpty
    }

    private func buildTreeNodes() -> [ShortcutTreeNode] {
        folderLookup = Dictionary(uniqueKeysWithValues: config.folders.map { ($0.id, $0) })
        let folderIDs = Set(folderLookup.keys)

        var foldersByParent: [UUID?: [ShortcutFolder]] = [:]
        for folder in config.folders {
            let normalizedParent = folder.parentID.flatMap { folderIDs.contains($0) ? $0 : nil }
            foldersByParent[normalizedParent, default: []].append(
                ShortcutFolder(id: folder.id, name: folder.name, parentID: normalizedParent)
            )
        }

        var itemsByFolder: [UUID?: [ShortcutItem]] = [:]
        for item in config.items {
            let normalizedFolderID = item.folderID.flatMap { folderIDs.contains($0) ? $0 : nil }
            var normalizedItem = item
            normalizedItem.folderID = normalizedFolderID
            itemsByFolder[normalizedFolderID, default: []].append(normalizedItem)
        }

        func build(parentID: UUID?) -> [ShortcutTreeNode] {
            var result: [ShortcutTreeNode] = []

            for folder in foldersByParent[parentID] ?? [] {
                let folderNode = ShortcutTreeNode(folder: folder)
                folderNode.children = build(parentID: folder.id)
                result.append(folderNode)
            }

            let shortcuts = itemsByFolder[parentID] ?? []
            result.append(contentsOf: shortcuts.map { ShortcutTreeNode(shortcut: $0) })
            return result
        }

        return build(parentID: nil)
    }

    @objc private func addFolder() {
        let parentID = selectedContextFolderID()
        promptForFolderName { [weak self] name in
            guard let self = self else { return }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }

            let siblingExists = self.config.folders.contains {
                $0.parentID == parentID && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame
            }
            if siblingExists {
                NSSound.beep()
                return
            }

            var folders = self.config.folders
            let newFolder = ShortcutFolder(name: trimmed, parentID: parentID)
            folders.append(newFolder)
            self.collapsedFolderIDs.remove(newFolder.id)
            self.persistCollapsedFolderState()
            self.pendingSelection = .folder(newFolder.id)
            self.config.folders = folders
        }
    }

    @objc private func addShortcut() {
        var items = config.items
        let newShortcut = ShortcutItem(folderID: selectedContextFolderID())
        items.append(newShortcut)
        pendingSelection = .shortcut(newShortcut.id)
        config.items = items
    }

    @objc private func moveSelectedShortcut() {
        if let folder = selectedFolder() {
            move(folder: folder)
            return
        }

        let shortcuts = selectedShortcuts()
        guard !shortcuts.isEmpty else {
            NSSound.beep()
            return
        }

        let options = folderMoveOptions()
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 28), pullsDown: false)
        popup.addItems(withTitles: options.map(\.title))

        let initialFolderID = firstCommonFolderID(in: shortcuts)
        if let index = options.firstIndex(where: { $0.folderID == initialFolderID }) {
            popup.selectItem(at: index)
        } else {
            popup.selectItem(at: 0)
        }

        let alert = NSAlert()
        alert.messageText = "Move Shortcut"
        alert.informativeText = "Choose destination folder."
        alert.addButton(withTitle: "Move")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = popup

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        let selectedIndex = popup.indexOfSelectedItem
        guard selectedIndex >= 0 && selectedIndex < options.count else { return }
        let destinationFolderID = options[selectedIndex].folderID

        let selectedIDs = Set(shortcuts.map(\.id))
        var items = config.items
        for index in items.indices where selectedIDs.contains(items[index].id) {
            items[index].folderID = destinationFolderID
        }
        if let first = shortcuts.first {
            pendingSelection = .shortcut(first.id)
        }
        config.items = items
    }
    
    private func move(folder: ShortcutFolder) {
        let blockedIDs = descendantFolderIDs(of: folder.id).union([folder.id])
        let options = folderParentMoveOptions(excluding: blockedIDs)

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 28), pullsDown: false)
        popup.addItems(withTitles: options.map(\.title))

        let currentParent = folder.parentID
        if let index = options.firstIndex(where: { $0.folderID == currentParent }) {
            popup.selectItem(at: index)
        } else {
            popup.selectItem(at: 0)
        }

        let alert = NSAlert()
        alert.messageText = "Move Folder"
        alert.informativeText = "Choose destination parent folder."
        alert.addButton(withTitle: "Move")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = popup

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }

        let selectedIndex = popup.indexOfSelectedItem
        guard selectedIndex >= 0 && selectedIndex < options.count else { return }
        let destinationParentID = options[selectedIndex].folderID

        var folders = config.folders
        guard let index = folders.firstIndex(where: { $0.id == folder.id }) else { return }
        folders[index].parentID = destinationParentID
        pendingSelection = .folder(folder.id)
        config.folders = folders
    }

    private func folderMoveOptions() -> [(title: String, folderID: UUID?)] {
        var options: [(title: String, folderID: UUID?)] = [("Root", nil)]
        let folders = config.folders
            .map { (title: folderDisplayName(for: $0.id), folderID: Optional($0.id)) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        options.append(contentsOf: folders)
        return options
    }

    private func folderParentMoveOptions(excluding blockedIDs: Set<UUID>) -> [(title: String, folderID: UUID?)] {
        var options: [(title: String, folderID: UUID?)] = [("Root", nil)]
        let folders = config.folders
            .filter { !blockedIDs.contains($0.id) }
            .map { (title: folderDisplayName(for: $0.id), folderID: Optional($0.id)) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        options.append(contentsOf: folders)
        return options
    }

    private func promptForFolderName(onConfirm: @escaping (String) -> Void) {
        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        textField.placeholderString = "Folder name"

        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Enter a folder name."
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        alert.accessoryView = textField

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return }
        onConfirm(textField.stringValue)
    }

    private func selectedContextFolderID() -> UUID? {
        guard let node = selectedNode() else { return nil }
        switch node.kind {
        case .folder:
            return node.folder?.id
        case .shortcut:
            return node.shortcut?.folderID
        }
    }

    private func selectedShortcuts() -> [ShortcutItem] {
        var result: [ShortcutItem] = []
        outlineView.selectedRowIndexes.forEach { row in
            guard let node = outlineView.item(atRow: row) as? ShortcutTreeNode,
                  node.kind == .shortcut,
                  let shortcut = node.shortcut else { return }
            result.append(shortcut)
        }
        return result
    }

    private func selectedFolder() -> ShortcutFolder? {
        guard outlineView.selectedRowIndexes.count == 1, let node = selectedNode(), node.kind == .folder else { return nil }
        return node.folder
    }

    private func selectedNode() -> ShortcutTreeNode? {
        let selectedRow = outlineView.selectedRow
        guard selectedRow >= 0 else { return nil }
        return outlineView.item(atRow: selectedRow) as? ShortcutTreeNode
    }

    private func updateItem(_ item: ShortcutItem) {
        var items = config.items
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        suppressReload = true
        config.items = items
        suppressReload = false
    }

    private func removeItem(id: UUID) {
        var items = config.items
        items.removeAll { $0.id == id }
        config.items = items
    }

    private func removeFolder(id: UUID) {
        guard isFolderEmpty(id: id) else {
            NSSound.beep()
            return
        }

        var folders = config.folders
        folders.removeAll { $0.id == id }
        collapsedFolderIDs.remove(id)
        persistCollapsedFolderState()
        config.folders = folders
    }

    private func currentSelectionTarget() -> SelectionTarget? {
        guard let node = selectedNode() else { return nil }
        switch node.kind {
        case .folder:
            if let id = node.folder?.id { return .folder(id) }
        case .shortcut:
            if let id = node.shortcut?.id { return .shortcut(id) }
        }
        return nil
    }

    private func restoreSelection(_ selection: SelectionTarget?) {
        guard let selection else { return }
        if let row = rowForSelection(selection) {
            outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            outlineView.scrollRowToVisible(row)
        }
    }

    private func rowForSelection(_ selection: SelectionTarget) -> Int? {
        var row: Int?
        walk(nodes: rootNodes) { node in
            guard row == nil else { return }
            switch selection {
            case .folder(let id):
                if node.folder?.id == id {
                    row = outlineView.row(forItem: node)
                }
            case .shortcut(let id):
                if node.shortcut?.id == id {
                    row = outlineView.row(forItem: node)
                }
            }
        }
        if let row, row >= 0 { return row }
        return nil
    }

    private func walk(nodes: [ShortcutTreeNode], visit: (ShortcutTreeNode) -> Void) {
        for node in nodes {
            visit(node)
            walk(nodes: node.children, visit: visit)
        }
    }

    private func folderDisplayName(for folderID: UUID) -> String {
        var components: [String] = []
        var seen = Set<UUID>()
        var currentID: UUID? = folderID

        while let id = currentID, !seen.contains(id), let folder = folderLookup[id] ?? config.folders.first(where: { $0.id == id }) {
            components.append(folder.name)
            seen.insert(id)
            currentID = folder.parentID
        }

        return components.reversed().joined(separator: " / ")
    }

    private func firstCommonFolderID(in shortcuts: [ShortcutItem]) -> UUID? {
        guard let first = shortcuts.first else { return nil }
        let candidate = first.folderID
        for shortcut in shortcuts where shortcut.folderID != candidate {
            return nil
        }
        return candidate
    }

    private func applyCollapsedFolderState() {
        walk(nodes: rootNodes) { [weak self] node in
            guard let self = self, let folderID = node.folder?.id else { return }
            if self.collapsedFolderIDs.contains(folderID) {
                self.outlineView.collapseItem(node, collapseChildren: false)
            } else {
                self.outlineView.expandItem(node, expandChildren: false)
            }
        }
    }

    private func loadCollapsedFolderState() {
        let rawValues = UserDefaults.standard.array(forKey: collapsedFoldersKey) as? [String] ?? []
        collapsedFolderIDs = Set(rawValues.compactMap(UUID.init(uuidString:)))
    }

    private func persistCollapsedFolderState() {
        let rawValues = collapsedFolderIDs.map(\.uuidString)
        UserDefaults.standard.set(rawValues, forKey: collapsedFoldersKey)
    }

    private func updateActionButtons() {
        moveShortcutButton.isEnabled = !selectedShortcuts().isEmpty || selectedFolder() != nil
    }

    private func isFolderEmpty(id: UUID) -> Bool {
        let hasSubfolders = config.folders.contains { $0.parentID == id }
        if hasSubfolders { return false }
        let hasItems = config.items.contains { $0.folderID == id }
        return !hasItems
    }

    private func descendantFolderIDs(of rootID: UUID) -> Set<UUID> {
        var descendants: Set<UUID> = []
        var queue: [UUID] = [rootID]

        while let current = queue.popLast() {
            let children = config.folders.filter { $0.parentID == current }.map(\.id)
            for child in children where !descendants.contains(child) {
                descendants.insert(child)
                queue.append(child)
            }
        }

        return descendants
    }

    private func syncShortcutColumnWidth() {
        guard let column = outlineView.tableColumns.first else { return }
        let visibleWidth = shortcutsScrollView.contentView.bounds.width
        guard visibleWidth > 0 else { return }
        let metrics = maximumVisibleShortcutMetrics()
        let requiredWidth = metrics.rowWidth
            + shortcutColumnPadding
            + (CGFloat(metrics.level) * outlineView.indentationPerLevel)
        let targetWidth = max(visibleWidth, requiredWidth)
        if abs(column.width - targetWidth) > 0.5 {
            column.width = targetWidth
        }
    }

    private func maximumVisibleShortcutMetrics() -> (level: Int, rowWidth: CGFloat) {
        var maxLevel = 0
        var maxRowWidth: CGFloat = 0
        let rowCount = outlineView.numberOfRows
        guard rowCount > 0 else { return (maxLevel, maxRowWidth) }

        for row in 0..<rowCount {
            guard let node = outlineView.item(atRow: row) as? ShortcutTreeNode,
                  node.kind == .shortcut,
                  let shortcut = node.shortcut else { continue }
            maxLevel = max(maxLevel, outlineView.level(forRow: row))
            maxRowWidth = max(maxRowWidth, ShortcutRowView.requiredWidth(for: shortcut.actionType))
        }
        return (maxLevel, maxRowWidth)
    }

    @objc private func toggleEnabled() {
        config.enabled = (enabledCheckbox.state == .on)
    }

    @objc private func toggleLaunchAtLogin() {
        let shouldEnable = (launchAtLoginCheckbox.state == .on)
        config.launchAtLogin = shouldEnable
        launchAgent.apply(shouldEnable: shouldEnable)
    }

    @objc private func requestAccessibility() {
        permissions.requestAccessibilityPermission()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.updatePermissionStatus()
        }
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func requestInputMonitoring() {
        permissions.requestInputMonitoringPermission()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.updatePermissionStatus()
        }
    }

    @objc private func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func updatePermissionStatus() {
        let accessibility = permissions.hasAccessibilityPermission()
        accessibilityStatusLabel.stringValue = accessibility ? "Accessibility: Granted" : "Accessibility: Not granted"
        accessibilityStatusLabel.textColor = accessibility ? .secondaryLabelColor : .systemRed

        let inputMonitoring = permissions.hasInputMonitoringPermission()
        inputMonitoringStatusLabel.stringValue = inputMonitoring ? "Input Monitoring: Granted" : "Input Monitoring: Not granted"
        inputMonitoringStatusLabel.textColor = inputMonitoring ? .secondaryLabelColor : .systemRed
    }
}

extension PreferencesViewController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let node = item as? ShortcutTreeNode {
            return node.children.count
        }
        return rootNodes.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let node = item as? ShortcutTreeNode {
            return node.children[index]
        }
        return rootNodes[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? ShortcutTreeNode else { return false }
        return node.kind == .folder
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let node = item as? ShortcutTreeNode else { return 26 }
        switch node.kind {
        case .folder:
            return 24
        case .shortcut:
            return 34
        }
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? ShortcutTreeNode else { return nil }

        switch node.kind {
        case .folder:
            guard let folder = node.folder else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("FolderCell")
            let cell = outlineView.makeView(withIdentifier: identifier, owner: self) as? FolderRowView ?? makeFolderCell(identifier: identifier)
            let count = shortcutCount(in: node)
            let canDelete = node.children.isEmpty && isFolderEmpty(id: folder.id)
            cell.configure(title: "\(folder.name) (\(count))", canDelete: canDelete)
            cell.onDelete = { [weak self] in
                self?.removeFolder(id: folder.id)
            }
            return cell

        case .shortcut:
            guard let shortcut = node.shortcut else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("ShortcutCell")
            let view = outlineView.makeView(withIdentifier: identifier, owner: self) as? ShortcutRowView ?? {
                let row = ShortcutRowView(item: shortcut)
                row.identifier = identifier
                return row
            }()

            view.item = shortcut
            view.onChange = { [weak self] updated in
                self?.updateItem(updated)
            }
            view.onDelete = { [weak self] in
                self?.removeItem(id: shortcut.id)
            }
            return view
        }
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        updateActionButtons()
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? ShortcutTreeNode,
              let folderID = node.folder?.id else { return }
        collapsedFolderIDs.insert(folderID)
        persistCollapsedFolderState()
        syncShortcutColumnWidth()
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? ShortcutTreeNode,
              let folderID = node.folder?.id else { return }
        collapsedFolderIDs.remove(folderID)
        persistCollapsedFolderState()
        syncShortcutColumnWidth()
    }

    private func makeFolderCell(identifier: NSUserInterfaceItemIdentifier) -> FolderRowView {
        let cell = FolderRowView()
        cell.identifier = identifier
        return cell
    }

    private func shortcutCount(in node: ShortcutTreeNode) -> Int {
        var count = 0
        func walk(_ current: ShortcutTreeNode) {
            if current.kind == .shortcut {
                count += 1
            }
            for child in current.children {
                walk(child)
            }
        }
        walk(node)
        return count
    }

    private func isInteractiveControlView(_ view: NSView) -> Bool {
        var current: NSView? = view
        while let check = current {
            if check is HotkeyRecorderView {
                return true
            }
            if check is NSButton || check is NSPopUpButton || check is NSSegmentedControl {
                return true
            }
            if let textField = check as? NSTextField, textField.isEditable {
                return true
            }
            current = check.superview
        }
        return false
    }
}

private final class ShortcutTreeNode: NSObject {
    enum Kind {
        case folder
        case shortcut
    }

    let kind: Kind
    let folder: ShortcutFolder?
    let shortcut: ShortcutItem?
    var children: [ShortcutTreeNode] = []

    init(folder: ShortcutFolder) {
        self.kind = .folder
        self.folder = folder
        self.shortcut = nil
    }

    init(shortcut: ShortcutItem) {
        self.kind = .shortcut
        self.folder = nil
        self.shortcut = shortcut
    }
}

private final class FolderRowView: NSTableCellView {
    var onDelete: (() -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let deleteButton = NSButton(title: "Delete", target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    func configure(title: String, canDelete: Bool) {
        titleLabel.stringValue = title
        deleteButton.isHidden = !canDelete
    }

    private func setup() {
        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Folder") {
            image.isTemplate = true
            iconView.image = image
        }

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .medium)

        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.target = self
        deleteButton.action = #selector(deletePressed)
        deleteButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        deleteButton.setContentHuggingPriority(.required, for: .horizontal)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(deleteButton)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 14),
            iconView.heightAnchor.constraint(equalToConstant: 14),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: deleteButton.leadingAnchor, constant: -8),

            deleteButton.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 8),
            deleteButton.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            deleteButton.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @objc private func deletePressed() {
        onDelete?()
    }
}

private final class ShortcutOutlineView: NSOutlineView {
    var shouldBypassRowSelection: ((NSView) -> Bool)?

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let hitView = hitTest(point), shouldBypassRowSelection?(hitView) == true {
            if containsHotkeyRecorder(startingAt: hitView), event.clickCount < 2 {
                // Single-click on hotkey control should only select row.
                let row = row(at: point)
                if row >= 0 {
                    selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                }
                return
            }

            var current: NSView? = hitView
            while let view = current {
                if shouldBypassRowSelection?(view) == true {
                    view.mouseDown(with: event)
                    return
                }
                current = view.superview
            }
            return
        }

        super.mouseDown(with: event)
    }

    private func containsHotkeyRecorder(startingAt view: NSView) -> Bool {
        var current: NSView? = view
        while let check = current {
            if check is HotkeyRecorderView {
                return true
            }
            current = check.superview
        }
        return false
    }
}

private enum SelectionTarget {
    case folder(UUID)
    case shortcut(UUID)
}
