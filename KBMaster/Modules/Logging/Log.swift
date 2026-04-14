import Foundation
import os

enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "com.studio11.kbmaster"

    static let app = Logger(subsystem: subsystem, category: "app")
    static let hotkey = Logger(subsystem: subsystem, category: "hotkey")
    static let typing = Logger(subsystem: subsystem, category: "typing")
    static let permissions = Logger(subsystem: subsystem, category: "permissions")
    static let launchd = Logger(subsystem: subsystem, category: "launchd")
}
