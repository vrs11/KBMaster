import AppKit

final class ShortcutRowView: NSView, NSTextFieldDelegate {
    static func requiredWidth(for actionType: ShortcutActionType) -> CGFloat {
        switch actionType {
        case .text:
            return 872
        case .function:
            return 652
        }
    }

    var item: ShortcutItem {
        didSet { updateUI() }
    }
    var onChange: ((ShortcutItem) -> Void)?
    var onDelete: (() -> Void)?

    private let enabledCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let hotkeyRecorder = HotkeyRecorderView(frame: .zero)
    private let modeSelector = NSSegmentedControl(labels: ["t", "fx"], trackingMode: .selectOne, target: nil, action: nil)
    private let commentField = NSTextField(string: "")
    private let snippetField = NSTextField(string: "")
    private let functionPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let removeButton = NSButton(title: "Remove", target: nil, action: nil)
    private let trailingSpacer = NSView(frame: .zero)
    private let rowStack = NSStackView()
    private var rowWidthConstraint: NSLayoutConstraint?

    init(item: ShortcutItem) {
        self.item = item
        super.init(frame: .zero)
        setup()
        updateUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        enabledCheckbox.target = self
        enabledCheckbox.action = #selector(toggleEnabled)
        enabledCheckbox.setButtonType(.switch)
        enabledCheckbox.controlSize = .regular
        enabledCheckbox.translatesAutoresizingMaskIntoConstraints = false
        enabledCheckbox.widthAnchor.constraint(equalToConstant: 18).isActive = true
        enabledCheckbox.setContentCompressionResistancePriority(.required, for: .horizontal)
        enabledCheckbox.setContentHuggingPriority(.required, for: .horizontal)

        hotkeyRecorder.translatesAutoresizingMaskIntoConstraints = false
        hotkeyRecorder.requiresDoubleClickToRecord = true
        hotkeyRecorder.heightAnchor.constraint(equalToConstant: 28).isActive = true
        hotkeyRecorder.widthAnchor.constraint(equalToConstant: 140).isActive = true
        hotkeyRecorder.setContentCompressionResistancePriority(.required, for: .horizontal)
        hotkeyRecorder.setContentHuggingPriority(.required, for: .horizontal)
        hotkeyRecorder.onChange = { [weak self] hotkey in
            guard let self = self else { return }
            self.item.hotkey = hotkey
            self.onChange?(self.item)
        }

        modeSelector.target = self
        modeSelector.action = #selector(modeDidChange)
        modeSelector.segmentStyle = .rounded
        modeSelector.toolTip = "t = text, fx = function"
        modeSelector.setWidth(30, forSegment: 0)
        modeSelector.setWidth(38, forSegment: 1)
        modeSelector.translatesAutoresizingMaskIntoConstraints = false
        modeSelector.widthAnchor.constraint(equalToConstant: 62).isActive = true
        modeSelector.setContentCompressionResistancePriority(.required, for: .horizontal)
        modeSelector.setContentHuggingPriority(.required, for: .horizontal)

        commentField.placeholderString = "Comment"
        commentField.delegate = self
        commentField.isBezeled = true
        commentField.translatesAutoresizingMaskIntoConstraints = false
        commentField.widthAnchor.constraint(equalToConstant: 150).isActive = true
        commentField.setContentCompressionResistancePriority(.required, for: .horizontal)
        commentField.setContentHuggingPriority(.required, for: .horizontal)

        snippetField.placeholderString = "Text to type"
        snippetField.delegate = self
        snippetField.isBezeled = true
        snippetField.translatesAutoresizingMaskIntoConstraints = false
        snippetField.widthAnchor.constraint(equalToConstant: 360).isActive = true
        snippetField.setContentHuggingPriority(.required, for: .horizontal)
        snippetField.setContentCompressionResistancePriority(.required, for: .horizontal)

        functionPopup.addItems(withTitles: TextTransformFunction.allCases.map(\.title))
        functionPopup.target = self
        functionPopup.action = #selector(functionDidChange)
        functionPopup.translatesAutoresizingMaskIntoConstraints = false
        functionPopup.widthAnchor.constraint(equalToConstant: 140).isActive = true
        functionPopup.setContentCompressionResistancePriority(.required, for: .horizontal)
        functionPopup.setContentHuggingPriority(.required, for: .horizontal)

        removeButton.target = self
        removeButton.action = #selector(removeRow)
        removeButton.translatesAutoresizingMaskIntoConstraints = false
        removeButton.widthAnchor.constraint(equalToConstant: 72).isActive = true
        removeButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        removeButton.setContentHuggingPriority(.required, for: .horizontal)

        trailingSpacer.translatesAutoresizingMaskIntoConstraints = false
        trailingSpacer.widthAnchor.constraint(equalToConstant: 14).isActive = true
        trailingSpacer.setContentCompressionResistancePriority(.required, for: .horizontal)
        trailingSpacer.setContentHuggingPriority(.required, for: .horizontal)

        rowStack.orientation = .horizontal
        rowStack.spacing = 8
        rowStack.alignment = .centerY
        rowStack.detachesHiddenViews = true
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        [enabledCheckbox, hotkeyRecorder, modeSelector, commentField, snippetField, functionPopup, removeButton, trailingSpacer]
            .forEach { rowStack.addArrangedSubview($0) }

        addSubview(rowStack)

        NSLayoutConstraint.activate([
            rowStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            rowStack.topAnchor.constraint(equalTo: topAnchor),
            rowStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        rowWidthConstraint = rowStack.widthAnchor.constraint(equalToConstant: Self.requiredWidth(for: item.actionType))
        rowWidthConstraint?.isActive = true
    }

    private func updateUI() {
        enabledCheckbox.state = item.enabled ? .on : .off
        hotkeyRecorder.hotkey = item.hotkey
        modeSelector.selectedSegment = (item.actionType == .text) ? 0 : 1
        commentField.stringValue = item.comment
        snippetField.stringValue = item.snippet
        if let function = item.function, let index = TextTransformFunction.allCases.firstIndex(of: function) {
            functionPopup.selectItem(at: index)
        } else {
            functionPopup.selectItem(at: 0)
        }
        updateInputVisibility()
    }

    @objc private func toggleEnabled() {
        item.enabled = (enabledCheckbox.state == .on)
        onChange?(item)
    }

    @objc private func removeRow() {
        onDelete?()
    }

    @objc private func modeDidChange() {
        let selectedType: ShortcutActionType = (modeSelector.selectedSegment == 1) ? .function : .text
        item.actionType = selectedType
        if selectedType == .function && item.function == nil {
            item.function = .camelCase
        }
        updateInputVisibility()
        onChange?(item)
    }

    @objc private func functionDidChange() {
        let index = functionPopup.indexOfSelectedItem
        guard index >= 0 && index < TextTransformFunction.allCases.count else { return }
        item.function = TextTransformFunction.allCases[index]
        onChange?(item)
    }

    func controlTextDidChange(_ obj: Notification) {
        if let field = obj.object as? NSTextField, field == commentField {
            item.comment = commentField.stringValue
        } else {
            item.snippet = snippetField.stringValue
        }
        onChange?(item)
    }

    private func updateInputVisibility() {
        let isTextMode = (item.actionType == .text)
        let isFunctionMode = (item.actionType == .function)

        snippetField.isHidden = !isTextMode
        functionPopup.isHidden = !isFunctionMode
        rowWidthConstraint?.constant = Self.requiredWidth(for: item.actionType)
        rowStack.needsLayout = true
    }
}
