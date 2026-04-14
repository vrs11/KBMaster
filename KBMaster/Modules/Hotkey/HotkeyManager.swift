import Foundation
import Carbon
import AppKit

final class HotkeyManager {
    static let shared = HotkeyManager()

    private var hotKeyRefs: [UUID: EventHotKeyRef] = [:]
    private var idToUUID: [UInt32: UUID] = [:]
    private var nextID: UInt32 = 1
    private var eventHandlerRef: EventHandlerRef?
    private let eventHandler: EventHandlerUPP

    var onHotkey: ((UUID) -> Void)?

    private init() {
        self.eventHandler = { _, eventRef, _ in
            guard let eventRef = eventRef else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(eventRef, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            if status == noErr && hotKeyID.signature == HotkeyManager.signature {
                if let uuid = HotkeyManager.shared.idToUUID[hotKeyID.id] {
                    HotkeyManager.shared.onHotkey?(uuid)
                }
            }
            return noErr
        }
        installEventHandler()
    }

    func register(hotkeys: [UUID: Hotkey]) {
        unregisterAll()

        for (uuid, hotkey) in hotkeys {
            registerSingle(uuid: uuid, hotkey: hotkey)
        }
    }

    func unregisterAll() {
        for (_, hotKeyRef) in hotKeyRefs {
            UnregisterEventHotKey(hotKeyRef)
        }
        hotKeyRefs.removeAll()
        idToUUID.removeAll()
        nextID = 1
    }

    private func registerSingle(uuid: UUID, hotkey: Hotkey) {
        guard hotkey.isValid else {
            Log.hotkey.error("Refusing to register invalid hotkey for \(uuid.uuidString)")
            return
        }

        let modifiers = carbonFlags(from: hotkey.modifiers)
        let id = nextID
        nextID += 1
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: HotkeyManager.signature, id: id)

        let status = RegisterEventHotKey(UInt32(hotkey.keyCode), modifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &hotKeyRef)
        if status != noErr {
            Log.hotkey.error("RegisterEventHotKey failed: \(status)")
            return
        }

        if let hotKeyRef = hotKeyRef {
            hotKeyRefs[uuid] = hotKeyRef
            idToUUID[id] = uuid
        }
    }

    private func installEventHandler() {
        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), eventHandler, 1, &eventSpec, nil, &eventHandlerRef)
        if status != noErr {
            Log.hotkey.error("InstallEventHandler failed: \(status)")
        }
    }

    private func carbonFlags(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        return carbon
    }

    private static let signature: OSType = {
        let chars: [UInt8] = [0x4b, 0x42, 0x4d, 0x31] // KBM1
        return OSType(chars[0]) << 24 | OSType(chars[1]) << 16 | OSType(chars[2]) << 8 | OSType(chars[3])
    }()
}
