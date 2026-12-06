import Foundation

struct StartupItem: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    let label: String
    let program: String
    let runAtLoad: Bool
    /// Only agents in ~/Library/LaunchAgents can be removed without admin rights.
    let isUserItem: Bool
    let scope: String
}

enum StartupScanner {
    static let loginItemsSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
    )!

    static func scan() -> [StartupItem] {
        let locations: [(URL, String, Bool)] = [
            (Paths.lib("LaunchAgents"), "Your launch agents", true),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), "All users · agents", false),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), "All users · daemons", false),
        ]
        return locations.flatMap { folder, scope, isUser in
            FileSizer.children(of: folder)
                .filter { $0.pathExtension == "plist" }
                .compactMap { parse($0, scope: scope, isUser: isUser) }
        }
        .sorted { ($0.isUserItem ? 0 : 1, $0.label.lowercased()) < ($1.isUserItem ? 0 : 1, $1.label.lowercased()) }
    }

    private static func parse(_ url: URL, scope: String, isUser: Bool) -> StartupItem? {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        let label = plist["Label"] as? String ?? url.deletingPathExtension().lastPathComponent
        let program = (plist["Program"] as? String)
            ?? (plist["ProgramArguments"] as? [String])?.first
            ?? "Unknown program"
        return StartupItem(
            url: url, label: label, program: program,
            runAtLoad: plist["RunAtLoad"] as? Bool ?? false,
            isUserItem: isUser, scope: scope
        )
    }

    /// Unloads a user agent from launchd, then moves its plist to the Trash.
    static func remove(_ item: StartupItem) -> String? {
        guard item.isUserItem else { return "\(item.label) is installed for all users and needs an administrator to remove." }
        let unload = Process()
        unload.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        unload.arguments = ["bootout", "gui/\(getuid())", item.url.path]
        unload.standardOutput = FileHandle.nullDevice
        unload.standardError = FileHandle.nullDevice
        try? unload.run()
        unload.waitUntilExit() // a non-zero exit just means it wasn't loaded

        do {
            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            return nil
        } catch {
            return "\(item.label): \(error.localizedDescription)"
        }
    }
}
