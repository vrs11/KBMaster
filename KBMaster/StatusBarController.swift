import AppKit

final class StatusBarController {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let config = ConfigStore.shared
    private let onPreferences: () -> Void

    private let enabledMenuItem = NSMenuItem(title: "Enable", action: #selector(toggleEnabled), keyEquivalent: "")

    init(onPreferences: @escaping () -> Void) {
        self.onPreferences = onPreferences
        setup()
        NotificationCenter.default.addObserver(self, selector: #selector(updateMenuState), name: ConfigStore.configDidChange, object: nil)
    }

    private func setup() {
        if let button = statusItem.button {
            button.title = ""
            if let image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "KBMaster") {
                image.isTemplate = true
                button.image = image
                button.imagePosition = .imageOnly
            }
        }

        enabledMenuItem.target = self

        let preferencesItem = NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ",")
        preferencesItem.target = self

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self

        menu.addItem(enabledMenuItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(preferencesItem)
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateMenuState()
    }

    @objc private func toggleEnabled() {
        config.enabled.toggle()
    }

    @objc private func openPreferences() {
        onPreferences()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func updateMenuState() {
        enabledMenuItem.state = config.enabled ? .on : .off
    }
}
