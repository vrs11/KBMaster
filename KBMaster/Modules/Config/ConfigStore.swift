import Foundation
import AppKit

final class ConfigStore {
    static let shared = ConfigStore()

    struct Keys {
        static let enabled = "enabled"
        static let launchAtLogin = "launchAtLogin"
        static let items = "items"
        static let folders = "folders"
        static let selectiveInsertHotkey = "selectiveInsertHotkey"
        static let legacySnippet = "snippet"
        static let legacyHotkeyKeyCode = "hotkey.keyCode"
        static let legacyHotkeyModifiers = "hotkey.modifiers"
    }

    static let configDidChange = Notification.Name("ConfigStore.configDidChange")

    private let defaults = UserDefaults.standard

    var enabled: Bool {
        didSet {
            guard enabled != oldValue else { return }
            persist()
        }
    }

    var items: [ShortcutItem] {
        didSet {
            guard items != oldValue else { return }
            persist()
        }
    }

    var folders: [ShortcutFolder] {
        didSet {
            guard folders != oldValue else { return }
            persist()
        }
    }

    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            persist()
        }
    }

    var selectiveInsertHotkey: Hotkey? {
        didSet {
            guard selectiveInsertHotkey != oldValue else { return }
            persist()
        }
    }

    private init() {
        let enabled = defaults.object(forKey: Keys.enabled) as? Bool ?? true
        let launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool ?? true

        self.enabled = enabled
        self.launchAtLogin = launchAtLogin
        if let data = defaults.data(forKey: Keys.selectiveInsertHotkey),
           let decoded = try? JSONDecoder().decode(Hotkey.self, from: data) {
            self.selectiveInsertHotkey = decoded
        } else {
            self.selectiveInsertHotkey = nil
        }

        if let data = defaults.data(forKey: Keys.items),
           let decoded = try? JSONDecoder().decode([ShortcutItem].self, from: data) {
            self.items = ConfigStore.pruneEmptyItems(decoded)
        } else {
            self.items = ConfigStore.pruneEmptyItems(ConfigStore.migrateLegacy(defaults: defaults))
        }

        if let data = defaults.data(forKey: Keys.folders),
           let decoded = try? JSONDecoder().decode([ShortcutFolder].self, from: data) {
            self.folders = decoded
        } else {
            self.folders = []
        }
    }

    private func persist() {
        defaults.set(enabled, forKey: Keys.enabled)
        defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)

        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: Keys.items)
        }
        if let data = try? JSONEncoder().encode(folders) {
            defaults.set(data, forKey: Keys.folders)
        }
        if let selectiveInsertHotkey {
            if let data = try? JSONEncoder().encode(selectiveInsertHotkey) {
                defaults.set(data, forKey: Keys.selectiveInsertHotkey)
            }
        } else {
            defaults.removeObject(forKey: Keys.selectiveInsertHotkey)
        }

        defaults.removeObject(forKey: Keys.legacySnippet)
        defaults.removeObject(forKey: Keys.legacyHotkeyKeyCode)
        defaults.removeObject(forKey: Keys.legacyHotkeyModifiers)

        NotificationCenter.default.post(name: ConfigStore.configDidChange, object: nil)
    }

    private static func migrateLegacy(defaults: UserDefaults) -> [ShortcutItem] {
        let legacySnippet = defaults.string(forKey: Keys.legacySnippet) ?? ""
        var legacyHotkey: Hotkey?

        if let keyCodeValue = defaults.object(forKey: Keys.legacyHotkeyKeyCode) as? Int,
           let modifiersValue = defaults.object(forKey: Keys.legacyHotkeyModifiers) as? UInt {
            let modifiers = NSEvent.ModifierFlags(rawValue: modifiersValue)
            legacyHotkey = Hotkey(keyCode: UInt32(keyCodeValue), modifiers: modifiers)
        }

        if legacyHotkey == nil && legacySnippet.isEmpty {
            return []
        }

        return [ShortcutItem(enabled: true, hotkey: legacyHotkey, snippet: legacySnippet)]
    }

    private static func pruneEmptyItems(_ items: [ShortcutItem]) -> [ShortcutItem] {
        items.filter { item in
            !(item.hotkey == nil && !item.hasPayload)
        }
    }
}
