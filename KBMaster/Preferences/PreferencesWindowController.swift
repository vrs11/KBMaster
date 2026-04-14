import AppKit

final class PreferencesWindowController: NSWindowController {
    init() {
        let viewController = PreferencesViewController()
        let window = NSWindow(contentViewController: viewController)
        window.title = "KBMaster Preferences"
        window.setContentSize(NSSize(width: 980, height: 620))
        window.minSize = NSSize(width: 860, height: 520)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window = window else { return }
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
