import Foundation
import Carbon

enum KeyCodeTranslator {
    static func displayString(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Return: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_Space: return "Space"
        case kVK_Delete: return "Delete"
        case kVK_Escape: return "Esc"
        default: break
        }

        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue() else {
            return "KeyCode \(keyCode)"
        }
        guard let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return "KeyCode \(keyCode)"
        }

        let layoutData = unsafeBitCast(data, to: CFData.self)
        let length = CFDataGetLength(layoutData)
        guard length > 0 else { return "KeyCode \(keyCode)" }

        guard let rawPtr = CFDataGetBytePtr(layoutData) else {
            return "KeyCode \(keyCode)"
        }

        let layoutPtr = UnsafeRawPointer(rawPtr).assumingMemoryBound(to: UCKeyboardLayout.self)

        var deadKeyState: UInt32 = 0
        var outLength: Int = 0
        var chars: [UniChar] = Array(repeating: 0, count: 4)

        let status = UCKeyTranslate(layoutPtr, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0,
                                    UInt32(LMGetKbdType()), UInt32(kUCKeyTranslateNoDeadKeysBit),
                                    &deadKeyState, chars.count, &outLength, &chars)
        if status == noErr, outLength > 0 {
            return String(utf16CodeUnits: chars, count: outLength).uppercased()
        }

        return "KeyCode \(keyCode)"
    }
}
