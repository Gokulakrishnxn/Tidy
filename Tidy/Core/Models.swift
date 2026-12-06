import AppKit
import Foundation
import SwiftUI

/// A single file or folder Tidy can remove.
struct CleanableItem: Identifiable, Hashable, Sendable {
    let id = UUID()
    let url: URL
    let name: String
    let size: Int64
    var isSelected: Bool
    var lastAccess: Date? = nil

    var displayPath: String { url.path.abbreviatingHome }
}

enum JunkCategory: String, CaseIterable, Identifiable, Sendable {
    case userCaches = "User Cache Files"
    case logs = "Log Files"
    case xcode = "Xcode Junk"
    case devCaches = "Developer Caches"
    case installers = "Unused Installers"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .userCaches: "archivebox"
        case .logs: "doc.text"
        case .xcode: "hammer"
        case .devCaches: "shippingbox"
        case .installers: "opticaldiscdrive"
        }
    }

    var detail: String {
        switch self {
        case .userCaches: "Temporary data apps rebuild when needed."
        case .logs: "Diagnostic logs and crash reports."
        case .xcode: "DerivedData, device support files and simulator caches."
        case .devCaches: "Homebrew, npm, pip, Yarn, CocoaPods and Gradle caches."
        case .installers: "Disk images and packages in Downloads. Not selected by default."
        }
    }
}

struct JunkGroup: Identifiable, Sendable {
    let category: JunkCategory
    var items: [CleanableItem]
    var id: String { category.id }
    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.filter(\.isSelected).reduce(0) { $0 + $1.size } }
}

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: URL { url }
    let url: URL
    let name: String
    let bundleID: String
    let version: String
    var size: Int64
    let lastUsed: Date?
    /// True for apps living on the sealed system volume (e.g. Safari), which can't be removed.
    let isSystemApp: Bool
}

struct TrashInfo: Sendable {
    let size: Int64
    let itemCount: Int
    let readable: Bool
}

enum Phase: Equatable {
    case idle
    case scanning(String)
    case ready
    case cleaning
    case done(freed: Int64)

    /// Identity of the phase ignoring progress text, so messages don't re-trigger transitions.
    var key: String {
        switch self {
        case .idle: "idle"
        case .scanning: "scanning"
        case .ready: "ready"
        case .cleaning: "cleaning"
        case .done: "done"
        }
    }

    var isBusy: Bool {
        switch self {
        case .scanning, .cleaning: true
        default: false
        }
    }
}

enum Module: String, CaseIterable, Identifiable, Hashable {
    case smartScan, junk, largeFiles, duplicates, uninstaller, startup, trash, performance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartScan: "Smart Scan"
        case .junk: "System Junk"
        case .largeFiles: "Large & Old Files"
        case .duplicates: "Duplicates"
        case .uninstaller: "Uninstaller"
        case .startup: "Startup Items"
        case .trash: "Trash"
        case .performance: "Performance"
        }
    }

    var subtitle: String {
        switch self {
        case .smartScan: "One click to find junk, check the Trash and review system health."
        case .junk: "Remove caches, logs and leftovers that pile up over time."
        case .largeFiles: "Find big files you may have forgotten about."
        case .duplicates: "Find identical copies of files and keep just one."
        case .startup: "See what launches in the background when you log in."
        case .uninstaller: "Remove apps together with the files they leave behind."
        case .trash: "See what's in your Trash and empty it."
        case .performance: "Watch CPU, memory and disk, and quit apps using too much memory."
        }
    }

    var symbol: String {
        switch self {
        case .smartScan: "sparkles"
        case .junk: "trash.circle"
        case .largeFiles: "doc.badge.ellipsis"
        case .duplicates: "square.on.square"
        case .startup: "power.circle"
        case .uninstaller: "xmark.app"
        case .trash: "trash"
        case .performance: "gauge.with.dots.needle.67percent"
        }
    }

    var tint: Color {
        switch self {
        case .smartScan: .purple
        case .junk: .pink
        case .largeFiles: .orange
        case .duplicates: .yellow
        case .startup: .indigo
        case .uninstaller: .blue
        case .trash: .green
        case .performance: .teal
        }
    }
}

extension Color {
    /// Bright accent for sparkles and highlights: white in Dark Mode, a deep ink in Light Mode
    /// so it doesn't vanish on a light background.
    static let glint = Color(nsColor: NSColor(name: "glint") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .white
            : NSColor(calibratedWhite: 0.15, alpha: 1)
    })

    /// Hairline border for cards that reads in both modes.
    static let hairline = Color(nsColor: NSColor(name: "hairline") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.07)
            : NSColor.black.withAlphaComponent(0.08)
    })
}

extension Int64 {
    var formattedBytes: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

extension UInt64 {
    var formattedBytes: String { Int64(clamping: self).formattedBytes }
}

extension String {
    var abbreviatingHome: String { (self as NSString).abbreviatingWithTildeInPath }
}

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let library = home.appendingPathComponent("Library")
    static let trash = home.appendingPathComponent(".Trash")

    static func lib(_ components: String...) -> URL {
        components.reduce(library) { $0.appendingPathComponent($1) }
    }
}
