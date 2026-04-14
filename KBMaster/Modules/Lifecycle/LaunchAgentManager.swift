import Foundation

final class LaunchAgentManager {
    private let label = "com.studio11.kbmaster"

    private var plistURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    private var executablePath: String? {
        Bundle.main.executableURL?.path
    }

    func apply(shouldEnable: Bool) {
        shouldEnable ? install() : uninstall()
    }

    func isInstalled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    private func install() {
        guard let executablePath = executablePath else {
            Log.launchd.error("Missing executable path; cannot install LaunchAgent")
            return
        }

        do {
            let plist = launchAgentPlist(executablePath: executablePath)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try FileManager.default.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: plistURL, options: .atomic)
        } catch {
            Log.launchd.error("Failed to write LaunchAgent plist: \(error.localizedDescription)")
            return
        }

        let uid = String(getuid())
        _ = runLaunchctl(["bootout", "gui/\(uid)", plistURL.path])
        let status = runLaunchctl(["bootstrap", "gui/\(uid)", plistURL.path])

        if status == 0 {
            Log.launchd.info("LaunchAgent installed")
        } else {
            Log.launchd.error("LaunchAgent bootstrap failed with status \(status)")
        }
    }

    private func uninstall() {
        let uid = String(getuid())
        _ = runLaunchctl(["bootout", "gui/\(uid)", plistURL.path])

        do {
            if FileManager.default.fileExists(atPath: plistURL.path) {
                try FileManager.default.removeItem(at: plistURL)
            }
            Log.launchd.info("LaunchAgent removed")
        } catch {
            Log.launchd.error("Failed to remove LaunchAgent plist: \(error.localizedDescription)")
        }
    }

    private func launchAgentPlist(executablePath: String) -> [String: Any] {
        return [
            "Label": label,
            "ProgramArguments": [executablePath],
            "RunAtLoad": true,
            "KeepAlive": true,
            "ProcessType": "Interactive"
        ]
    }

    @discardableResult
    private func runLaunchctl(_ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe

        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8), !output.isEmpty {
                    Log.launchd.error("launchctl output: \(output)")
                }
            }
            return process.terminationStatus
        } catch {
            Log.launchd.error("Failed to run launchctl: \(error.localizedDescription)")
            return 1
        }
    }
}
