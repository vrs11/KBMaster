import AppKit
import ApplicationServices
import Carbon

final class SelectedTextReader {
    func readSelectedText() -> String? {
        if let text = readUsingAccessibility(), !text.isEmpty {
            return text
        }
        return readUsingCopyShortcut()
    }

    private func readUsingAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focused
        )

        guard status == .success, let focused else {
            return nil
        }
        guard CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return nil
        }
        let focusedElement = unsafeBitCast(focused, to: AXUIElement.self)

        var selected: CFTypeRef?
        let selectedStatus = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXSelectedTextAttribute as CFString,
            &selected
        )

        guard selectedStatus == .success else { return nil }
        return selected as? String
    }

    private func readUsingCopyShortcut() -> String? {
        let pasteboard = NSPasteboard.general
        let snapshot = snapshotPasteboard(pasteboard)
        let startChangeCount = pasteboard.changeCount

        triggerCopyShortcut()

        // Give the frontmost app a short moment to place selection into clipboard.
        usleep(180_000)

        let copiedText: String?
        if pasteboard.changeCount != startChangeCount {
            copiedText = pasteboard.string(forType: .string)
        } else {
            copiedText = nil
        }

        restorePasteboard(snapshot, to: pasteboard)
        return copiedText
    }

    private func triggerCopyShortcut() {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }

        let commandCode = CGKeyCode(kVK_Command)
        let copyCode = CGKeyCode(kVK_ANSI_C)

        guard
            let commandDown = CGEvent(keyboardEventSource: source, virtualKey: commandCode, keyDown: true),
            let copyDown = CGEvent(keyboardEventSource: source, virtualKey: copyCode, keyDown: true),
            let copyUp = CGEvent(keyboardEventSource: source, virtualKey: copyCode, keyDown: false),
            let commandUp = CGEvent(keyboardEventSource: source, virtualKey: commandCode, keyDown: false)
        else {
            return
        }

        commandDown.flags = .maskCommand
        copyDown.flags = .maskCommand
        copyUp.flags = .maskCommand
        commandUp.flags = []

        commandDown.post(tap: .cgSessionEventTap)
        copyDown.post(tap: .cgSessionEventTap)
        copyUp.post(tap: .cgSessionEventTap)
        commandUp.post(tap: .cgSessionEventTap)
    }

    private struct PasteboardSnapshot {
        let items: [NSPasteboardItem]
    }

    private func snapshotPasteboard(_ pasteboard: NSPasteboard) -> PasteboardSnapshot {
        let copiedItems: [NSPasteboardItem] = (pasteboard.pasteboardItems ?? []).map { item in
            let clone = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) {
                    clone.setData(data, forType: type)
                }
            }
            return clone
        }

        return PasteboardSnapshot(items: copiedItems)
    }

    private func restorePasteboard(_ snapshot: PasteboardSnapshot, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        if !snapshot.items.isEmpty {
            pasteboard.writeObjects(snapshot.items)
        }
    }
}
