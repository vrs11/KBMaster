import AppKit

enum MainMenuBuilder {
    static func install(preferencesHandler: @escaping () -> Void) {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appName = ProcessInfo.processInfo.processName
        appMenuItem.title = appName
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()

        let aboutItem = NSMenuItem(title: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        aboutItem.target = NSApp
        appMenu.addItem(aboutItem)
        appMenu.addItem(NSMenuItem.separator())

        let preferencesItem = NSMenuItem(title: "Preferences…", action: #selector(MenuActionTarget.handlePreferencesMenu), keyEquivalent: ",")
        preferencesItem.target = MenuActionTarget.shared
        MenuActionTarget.shared.onPreferences = preferencesHandler
        appMenu.addItem(preferencesItem)

        appMenu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        appMenu.addItem(quitItem)

        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }
}

private final class MenuActionTarget: NSObject {
    static let shared = MenuActionTarget()
    var onPreferences: (() -> Void)?

    @objc func handlePreferencesMenu() {
        onPreferences?()
    }
}
