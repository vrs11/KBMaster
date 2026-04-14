import AppKit
import Carbon

final class HotkeyRecorderView: NSView {
    var requiresDoubleClickToRecord: Bool = true {
        didSet { updateLabel() }
    }

    var hotkey: Hotkey? {
        didSet { updateLabel() }
    }
    var onChange: ((Hotkey?) -> Void)?

    private let label = NSTextField(labelWithString: "Click to Record")
    private var isRecording = false

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor

        label.alignment = .center
        label.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        label.isSelectable = false
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateLabel()
    }

    override func mouseDown(with event: NSEvent) {
        if requiresDoubleClickToRecord && event.clickCount < 2 {
            selectEnclosingRow(for: event)
            return
        }
        beginRecording()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        return self
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return }

        if event.keyCode == UInt16(kVK_Escape) {
            isRecording = false
            updateLabel()
            return
        }

        if event.keyCode == UInt16(kVK_Delete) || event.keyCode == UInt16(kVK_ForwardDelete) {
            hotkey = nil
            onChange?(nil)
            isRecording = false
            updateLabel()
            return
        }

        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let keyCode = UInt32(event.keyCode)

        if isModifierKeyCode(keyCode) {
            return
        }

        let newHotkey = Hotkey(keyCode: keyCode, modifiers: flags)
        guard newHotkey.isValid else {
            NSSound.beep()
            return
        }

        hotkey = newHotkey
        onChange?(newHotkey)
        isRecording = false
        updateLabel()
    }

    private func isModifierKeyCode(_ keyCode: UInt32) -> Bool {
        let modifierKeyCodes: Set<UInt32> = [
            UInt32(kVK_Command), UInt32(kVK_RightCommand),
            UInt32(kVK_Shift), UInt32(kVK_RightShift),
            UInt32(kVK_Option), UInt32(kVK_RightOption),
            UInt32(kVK_Control), UInt32(kVK_RightControl),
            UInt32(kVK_Function)
        ]
        return modifierKeyCodes.contains(keyCode)
    }

    private func updateLabel() {
        if isRecording {
            label.stringValue = "Recording..."
        } else if let hotkey = hotkey {
            label.stringValue = HotkeyDisplay.string(for: hotkey)
        } else {
            label.stringValue = requiresDoubleClickToRecord ? "Double-click to Record" : "Click to Record"
        }
    }

    private func beginRecording() {
        window?.makeFirstResponder(self)
        isRecording = true
        label.stringValue = "Recording..."
    }

    private func selectEnclosingRow(for event: NSEvent) {
        var current: NSView? = superview
        while let view = current {
            if let tableView = view as? NSTableView {
                let point = tableView.convert(event.locationInWindow, from: nil)
                let row = tableView.row(at: point)
                if row >= 0 {
                    tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                }
                return
            }
            current = view.superview
        }
    }

}

enum HotkeyDisplay {
    static func string(for hotkey: Hotkey) -> String {
        let modifiers = modifierText(for: hotkey.modifiers)
        let key = KeyCodeTranslator.displayString(for: hotkey.keyCode)
        return modifiers + key
    }

    private static func modifierText(for flags: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if flags.contains(.command) { parts.append("Cmd") }
        if flags.contains(.option) { parts.append("Opt") }
        if flags.contains(.control) { parts.append("Ctrl") }
        if flags.contains(.shift) { parts.append("Shift") }
        if parts.isEmpty { return "" }
        return parts.joined(separator: "+") + "+"
    }
}
