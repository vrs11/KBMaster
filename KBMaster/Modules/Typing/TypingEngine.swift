import Foundation
import AppKit
import Carbon

final class TypingEngine {
    private let interKeyDelay: TimeInterval = 0.015

    func type(text: String, reselectAfterTyping: Bool = false) {
        guard !text.isEmpty else { return }
        // Give hotkey modifiers a moment to release before typing.
        usleep(60000)

        for character in text {
            postUnicode(character)
            Thread.sleep(forTimeInterval: interKeyDelay)
        }

        if reselectAfterTyping {
            reselectTypedText(characterCount: text.count)
        }
    }

    private func postUnicode(_ character: Character) {
        let string = String(character)
        var utf16 = Array(string.utf16)

        guard let source = CGEventSource(stateID: .combinedSessionState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) else {
            Log.typing.error("Failed to create unicode keyDown event")
            return
        }
        keyDown.flags = []
        keyDown.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
        keyDown.post(tap: .cgSessionEventTap)

        guard let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else {
            Log.typing.error("Failed to create unicode keyUp event")
            return
        }
        keyUp.flags = []
        keyUp.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
        keyUp.post(tap: .cgSessionEventTap)
    }

    private func reselectTypedText(characterCount: Int) {
        guard characterCount > 0 else { return }
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }

        usleep(45000)

        let leftArrow = CGKeyCode(kVK_LeftArrow)
        for _ in 0..<characterCount {
            guard
                let keyDown = CGEvent(keyboardEventSource: source, virtualKey: leftArrow, keyDown: true),
                let keyUp = CGEvent(keyboardEventSource: source, virtualKey: leftArrow, keyDown: false)
            else {
                return
            }

            keyDown.flags = .maskShift
            keyUp.flags = .maskShift
            keyDown.post(tap: .cgSessionEventTap)
            keyUp.post(tap: .cgSessionEventTap)
            Thread.sleep(forTimeInterval: interKeyDelay / 2.0)
        }
    }
}
