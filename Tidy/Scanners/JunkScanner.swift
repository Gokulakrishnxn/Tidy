import Foundation

enum JunkScanner {
    /// Caches that belong to system services or sync engines. Deleting them is pointless or risky.
    private static let protectedCaches: Set<String> = [
        "com.apple.bird", "CloudKit", "com.apple.akd", "FamilyCircle",
        "com.apple.containermanagerd", "com.apple.homed", "com.apple.ap.adprivacyd",
        "com.apple.Safari.SafeBrowsing", "com.apple.nsurlsessiond",
    ]

    /// Folders in ~/Library/Caches reported under Developer Caches instead.
    private static let devCacheNames: Set<String> = [
        "Homebrew", "pip", "Yarn", "CocoaPods", "org.swift.swiftpm", "node-gyp", "pnpm",
    ]

    private static let minimumSize: Int64 = 4 * 1024

    static func scan(progress: @Sendable (String) -> Void) -> [JunkGroup] {
        JunkCategory.allCases.compactMap { category in
            progress("Scanning \(category.rawValue.lowercased())…")
            let items = candidates(for: category)
                .compactMap { url -> CleanableItem? in
                    let size = FileSizer.size(of: url)
                    guard size >= minimumSize else { return nil }
                    return CleanableItem(
                        url: url,
                        name: displayName(for: url),
                        size: size,
                        isSelected: category != .installers
                    )
                }
                .sorted { $0.size > $1.size }
            return items.isEmpty ? nil : JunkGroup(category: category, items: items)
        }
    }

    private static func candidates(for category: JunkCategory) -> [URL] {
        let ownID = Bundle.main.bundleIdentifier ?? "app.tidy.Tidy"
        switch category {
        case .userCaches:
            return FileSizer.children(of: Paths.lib("Caches")).filter {
                let name = $0.lastPathComponent
                return name != ownID && !protectedCaches.contains(name) && !devCacheNames.contains(name)
            }

        case .logs:
            return FileSizer.children(of: Paths.lib("Logs"))

        case .xcode:
            let dev = Paths.lib("Developer")
            return FileSizer.children(of: dev.appendingPathComponent("Xcode/DerivedData"))
                + FileSizer.children(of: dev.appendingPathComponent("Xcode/iOS DeviceSupport"))
                + FileSizer.children(of: dev.appendingPathComponent("Xcode/watchOS DeviceSupport"))
                + [dev.appendingPathComponent("CoreSimulator/Caches")].filter(FileSizer.exists)

        case .devCaches:
            let home = Paths.home
            let fromLibrary = devCacheNames.map { Paths.lib("Caches", $0) }
            let dotted = [".npm/_cacache", ".gradle/caches", ".cache/pip", ".yarn/cache"]
                .map { home.appendingPathComponent($0) }
            return (fromLibrary + dotted).filter(FileSizer.exists)

        case .installers:
            let downloads = Paths.home.appendingPathComponent("Downloads")
            let extensions: Set<String> = ["dmg", "pkg", "mpkg", "xip", "iso"]
            return FileSizer.children(of: downloads).filter {
                extensions.contains($0.pathExtension.lowercased())
            }
        }
    }

    private static func displayName(for url: URL) -> String {
        let name = url.lastPathComponent
        // Turn "com.google.Chrome" into something friendlier when we can.
        if let appURL = NSWorkspaceLookup.appURL(forBundleID: name) {
            return appURL.deletingPathExtension().lastPathComponent
        }
        return name
    }
}

import AppKit

enum NSWorkspaceLookup {
    static func appURL(forBundleID id: String) -> URL? {
        guard id.contains("."), id.split(separator: ".").count >= 3 else { return nil }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }
}
