import AppKit
import Foundation

enum AppScanner {
    static func scanApps(progress: @Sendable (String) -> Void) -> [InstalledApp] {
        let roots = [
            URL(fileURLWithPath: "/Applications"),
            Paths.home.appendingPathComponent("Applications"),
        ]
        var bundles: [URL] = []
        for root in roots {
            for url in FileSizer.children(of: root) {
                if url.pathExtension == "app" {
                    bundles.append(url)
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    // One level of folders, e.g. /Applications/Utilities or vendor folders.
                    bundles += FileSizer.children(of: url).filter { $0.pathExtension == "app" }
                }
            }
        }

        progress("Measuring \(bundles.count) apps…")
        var apps = [InstalledApp?](repeating: nil, count: bundles.count)
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: bundles.count) { i in
            let url = bundles[i]
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return }
            let info = bundle.infoDictionary ?? [:]
            let name = (info["CFBundleDisplayName"] as? String)
                ?? (info["CFBundleName"] as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let lastUsed = (try? url.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
            let resolved = url.resolvingSymlinksInPath()
            let isSystem = resolved.path.hasPrefix("/System/")
            let app = InstalledApp(
                url: url,
                name: name,
                bundleID: id,
                version: info["CFBundleShortVersionString"] as? String ?? "",
                size: FileSizer.size(of: resolved),
                lastUsed: lastUsed,
                isSystemApp: isSystem
            )
            lock.lock(); apps[i] = app; lock.unlock()
        }
        return apps.compactMap { $0 }.sorted { $0.size > $1.size }
    }

    private static let leftoverFolders = [
        "Application Support", "Caches", "Preferences", "Containers", "Group Containers",
        "Logs", "Saved Application State", "HTTPStorages", "WebKit", "Cookies",
        "LaunchAgents", "Application Scripts",
    ]

    /// Files in ~/Library that belong to the app, matched by bundle ID or exact app name.
    static func leftovers(for app: InstalledApp) -> [CleanableItem] {
        let id = app.bundleID.lowercased()
        let name = app.name.lowercased()
        let folderName = app.url.deletingPathExtension().lastPathComponent.lowercased()

        var found: [CleanableItem] = []
        for folder in leftoverFolders {
            for url in FileSizer.children(of: Paths.lib(folder)) {
                let component = url.lastPathComponent.lowercased()
                let stem = url.deletingPathExtension().lastPathComponent.lowercased()
                let matchesID = component == id || stem == id
                    || component.hasPrefix(id + ".") || component.hasSuffix("." + id)
                let matchesName = name.count >= 4 && (component == name || component == folderName)
                guard matchesID || matchesName else { continue }
                found.append(CleanableItem(
                    url: url,
                    name: "\(folder) › \(url.lastPathComponent)",
                    size: FileSizer.size(of: url),
                    isSelected: true
                ))
            }
        }
        return found.sorted { $0.size > $1.size }
    }

    static func runningInstances(of app: InstalledApp) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID)
    }
}

enum TrashScanner {
    static func scan() -> TrashInfo {
        guard let children = try? FileManager.default.contentsOfDirectory(
            at: Paths.trash, includingPropertiesForKeys: nil, options: []
        ) else {
            return TrashInfo(size: 0, itemCount: 0, readable: false)
        }
        let visible = children.filter { $0.lastPathComponent != ".DS_Store" }
        let size = visible.reduce(Int64(0)) { $0 + FileSizer.size(of: $1) }
        return TrashInfo(size: size, itemCount: visible.count, readable: true)
    }

    /// Empties ~/.Trash directly, falling back to asking Finder (needs Automation permission).
    static func empty() -> String? {
        let fm = FileManager.default
        if let children = try? fm.contentsOfDirectory(at: Paths.trash, includingPropertiesForKeys: nil) {
            var failed = false
            for child in children {
                do { try fm.removeItem(at: child) } catch { failed = true }
            }
            if !failed { return nil }
        }
        var error: NSDictionary?
        NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&error)
        if let error {
            return error[NSAppleScript.errorMessage] as? String ?? "Finder could not empty the Trash."
        }
        return nil
    }
}
