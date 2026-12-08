import Foundation

/// Manages Login Item persistence via `~/Library/LaunchAgents/com.nailong.cursor.plist`.
/// Using a user LaunchAgent works reliably for ad-hoc signed / unsigned open-source `.app` bundles
/// across macOS 12 through macOS 15+.
enum LoginItemManager {
    static let label = "com.nailong.cursor"

    private static var launchAgentsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    static var plistURL: URL {
        launchAgentsDir.appendingPathComponent("\(label).plist")
    }

    static var isEnabled: Bool {
        guard FileManager.default.fileExists(atPath: plistURL.path),
              let data = try? Data(contentsOf: plistURL),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let args = dict["ProgramArguments"] as? [String],
              let target = args.first
        else {
            return false
        }
        return FileManager.default.fileExists(atPath: target)
    }

    static func setEnabled(_ enabled: Bool) throws {
        let fm = FileManager.default
        if enabled {
            try fm.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
            let executablePath = Bundle.main.executablePath ?? CommandLine.arguments[0]
            let plist: [String: Any] = [
                "Label": label,
                "ProgramArguments": [executablePath],
                "RunAtLoad": true,
                "KeepAlive": false,
                "ProcessType": "Interactive",
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: plistURL, options: .atomic)
        } else if fm.fileExists(atPath: plistURL.path) {
            try fm.removeItem(at: plistURL)
        }
    }
}
