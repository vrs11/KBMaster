import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let selectiveInsertShortcutID = UUID(uuidString: "8A8D8A0A-3C28-4F7B-BF58-4D79EE54A7F0")!

    private let config = ConfigStore.shared
    private let hotkeyManager = HotkeyManager.shared
    private let typingEngine = TypingEngine()
    private let selectedTextReader = SelectedTextReader()
    private let selectiveInsertPicker = SelectiveInsertPicker()
    private let permissions = PermissionsChecker()
    private let launchAgent = LaunchAgentManager()
    private let authentication = AuthenticationManager()

    private var statusBarController: StatusBarController?
    private var preferencesWindowController: PreferencesWindowController?
    private var didShowAccessibilityAlert = false
    private var didShowInputMonitoringAlert = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let preferencesWindowController = PreferencesWindowController()
        self.preferencesWindowController = preferencesWindowController

        let showPreferences: () -> Void = { [weak self] in
            guard let self = self else { return }
            self.showPreferencesWithAuth()
        }

        statusBarController = StatusBarController(onPreferences: showPreferences)

        MainMenuBuilder.install(preferencesHandler: showPreferences)

        hotkeyManager.onHotkey = { [weak self] id in
            self?.handleHotkey(id: id)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(configDidChange), name: ConfigStore.configDidChange, object: nil)

        if config.launchAtLogin {
            launchAgent.apply(shouldEnable: true)
        }

        registerHotkeyIfNeeded()

        if config.items.isEmpty {
            DispatchQueue.main.async { [weak self] in
                self?.showPreferencesWithAuth()
            }
        }
    }

    @objc private func configDidChange() {
        registerHotkeyIfNeeded()
    }

    private func registerHotkeyIfNeeded() {
        guard config.enabled else {
            hotkeyManager.unregisterAll()
            return
        }

        let active = config.items.filter { $0.enabled && $0.hotkey != nil }
        var mapped: [UUID: Hotkey] = [:]
        for item in active {
            if let hotkey = item.hotkey {
                mapped[item.id] = hotkey
            }
        }
        if let selectiveInsertHotkey = config.selectiveInsertHotkey {
            mapped[Self.selectiveInsertShortcutID] = selectiveInsertHotkey
        }

        hotkeyManager.register(hotkeys: mapped)
    }

    private func handleHotkey(id: UUID) {
        guard config.enabled else { return }
        if id == Self.selectiveInsertShortcutID {
            guard ensurePermissions() else { return }
            DispatchQueue.main.async { [weak self] in
                self?.handleSelectiveInsertHotkey()
            }
            return
        }

        guard let item = config.items.first(where: { $0.id == id }) else { return }
        guard item.enabled else { return }

        guard ensurePermissions() else { return }

        DispatchQueue.global(qos: .userInitiated).async { [item, typingEngine, selectedTextReader] in
            let outputText: String

            switch item.actionType {
            case .text:
                guard !item.snippet.isEmpty else { return }
                outputText = item.snippet

            case .function:
                guard let function = item.function else {
                    Log.typing.error("Shortcut function is missing for item \(item.id.uuidString)")
                    return
                }
                guard let selectedText = selectedTextReader.readSelectedText(), !selectedText.isEmpty else {
                    Log.typing.error("No selected text found for function shortcut \(item.id.uuidString)")
                    DispatchQueue.main.async {
                        NSSound.beep()
                    }
                    return
                }

                outputText = TextTransformService.apply(function: function, to: selectedText)
                guard !outputText.isEmpty else { return }
            }

            let shouldReselect = (item.actionType == .function)
            typingEngine.type(text: outputText, reselectAfterTyping: shouldReselect)
        }
    }

    private func ensurePermissions() -> Bool {
        let hasAccessibility = permissions.hasAccessibilityPermission()
        let hasInputMonitoring = permissions.hasInputMonitoringPermission()

        if !hasAccessibility {
            Log.permissions.error("Missing Accessibility permission")
            permissions.requestAccessibilityPermission()
            showAccessibilityAlertIfNeeded()
            return false
        }

        if !hasInputMonitoring {
            Log.permissions.error("Missing Input Monitoring permission")
            permissions.requestInputMonitoringPermission()
            showInputMonitoringAlertIfNeeded()
            return false
        }

        return true
    }

    private func handleSelectiveInsertHotkey() {
        let options = SelectiveInsertOptionBuilder.build(from: config.items)
        guard !options.isEmpty else {
            NSSound.beep()
            return
        }

        let targetApp = NSWorkspace.shared.frontmostApplication
        selectiveInsertPicker.present(options: options) { [weak self] selected in
            guard let self = self else { return }
            self.restoreFocus(to: targetApp)

            guard let selected else { return }

            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.12) { [typingEngine] in
                typingEngine.type(text: selected.text)
            }
        }
    }

    private func restoreFocus(to app: NSRunningApplication?) {
        guard let app else { return }
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        _ = app.activate(options: [.activateIgnoringOtherApps])
    }

    private func showAccessibilityAlertIfNeeded() {
        guard !didShowAccessibilityAlert else { return }
        didShowAccessibilityAlert = true

        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Accessibility Permission Required"
            alert.informativeText = "Enable Accessibility for KBMaster in System Settings > Privacy & Security > Accessibility."
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "OK")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    private func showInputMonitoringAlertIfNeeded() {
        guard !didShowInputMonitoringAlert else { return }
        didShowInputMonitoringAlert = true

        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Input Monitoring Permission Required"
            alert.informativeText = "Enable Input Monitoring for KBMaster in System Settings > Privacy & Security > Input Monitoring."
            alert.addButton(withTitle: "Open Settings")
            alert.addButton(withTitle: "OK")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }

    private func showPreferencesWithAuth() {
        authentication.authenticate(reason: "Authenticate to open KBMaster Preferences") { [weak self] success in
            guard success else { return }
            self?.preferencesWindowController?.show()
        }
    }
}
