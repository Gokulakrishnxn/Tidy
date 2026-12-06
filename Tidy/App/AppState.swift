import AppKit
import SwiftUI
import Foundation
import Observation

@Observable @MainActor
final class AppState {
    var selection: Module? = .smartScan

    var junkGroups: [JunkGroup] = []
    var junkPhase: Phase = .idle

    var largeFiles: [CleanableItem] = []
    var largePhase: Phase = .idle
    var largeMinSize: Int64 = 100 * 1_000_000

    var apps: [InstalledApp] = []
    var appsPhase: Phase = .idle

    var duplicates: [DuplicateGroup] = []
    var duplicatesPhase: Phase = .idle

    var startupItems: [StartupItem] = []
    var startupPhase: Phase = .idle

    var trash: TrashInfo?
    var trashPhase: Phase = .idle

    var smartPhase: Phase = .idle
    var hasFullDiskAccess = Permissions.hasFullDiskAccess
    var errors: [String] = []

    var deletePermanently: Bool { UserDefaults.standard.bool(forKey: "deletePermanently") }

    var junkSelectedSize: Int64 { junkGroups.reduce(0) { $0 + $1.selectedSize } }
    var junkTotalSize: Int64 { junkGroups.reduce(0) { $0 + $1.totalSize } }

    // MARK: Progress plumbing

    private func reporter(_ keyPath: ReferenceWritableKeyPath<AppState, Phase>) -> @Sendable (String) -> Void {
        { [weak self] message in
            Task { @MainActor in
                guard let self, self[keyPath: keyPath].isBusy else { return }
                self[keyPath: keyPath] = .scanning(message)
            }
        }
    }

    // MARK: Smart Scan

    func smartScan() async {
        smartPhase = .scanning("Looking for junk…")
        hasFullDiskAccess = Permissions.hasFullDiskAccess
        async let junk: Void = scanJunk()
        async let trash: Void = scanTrash()
        _ = await (junk, trash)
        smartPhase = .ready
    }

    func smartClean() async {
        smartPhase = .cleaning
        let freed = await cleanJunk()
        smartPhase = .done(freed: freed)
    }

    // MARK: Junk

    func scanJunk() async {
        junkPhase = .scanning("Preparing…")
        let report = reporter(\.junkPhase)
        junkGroups = await Task.detached(priority: .userInitiated) {
            JunkScanner.scan(progress: report)
        }.value
        junkPhase = .ready
    }

    @discardableResult
    func cleanJunk() async -> Int64 {
        let items = junkGroups.flatMap { $0.items.filter(\.isSelected) }
        junkPhase = .cleaning
        let result = await remove(items)
        junkGroups = junkGroups.compactMap { group in
            var group = group
            group.items.removeAll { result.removed.contains($0.url) }
            return group.items.isEmpty ? nil : group
        }
        junkPhase = .done(freed: result.freed)
        return result.freed
    }

    // MARK: Large files

    func scanLargeFiles() async {
        largePhase = .scanning("Starting…")
        let report = reporter(\.largePhase)
        let minSize = largeMinSize
        largeFiles = await Task.detached(priority: .userInitiated) {
            LargeFileScanner.scan(minSize: minSize, progress: report)
        }.value
        largePhase = .ready
    }

    func removeLargeFiles() async {
        let items = largeFiles.filter(\.isSelected)
        largePhase = .cleaning
        let result = await remove(items)
        largeFiles.removeAll { result.removed.contains($0.url) }
        largePhase = .done(freed: result.freed)
    }

    // MARK: Duplicates

    var duplicatesSelectedSize: Int64 { duplicates.reduce(0) { $0 + $1.selectedSize } }

    func scanDuplicates() async {
        duplicatesPhase = .scanning("Indexing files…")
        let report = reporter(\.duplicatesPhase)
        duplicates = await Task.detached(priority: .userInitiated) {
            DuplicateScanner.scan(progress: report)
        }.value
        duplicatesPhase = .ready
    }

    func removeDuplicates() async {
        let items = duplicates.flatMap { $0.files.filter(\.isSelected) }
        duplicatesPhase = .cleaning
        let result = await remove(items)
        duplicates = duplicates.compactMap { group in
            var group = group
            group.files.removeAll { result.removed.contains($0.url) }
            return group.files.count > 1 ? group : nil
        }
        duplicatesPhase = .done(freed: result.freed)
    }

    // MARK: Startup items

    func scanStartup() async {
        startupPhase = .scanning("Reading launch agents…")
        startupItems = await Task.detached { StartupScanner.scan() }.value
        startupPhase = .ready
    }

    func removeStartupItem(_ item: StartupItem) async {
        if let error = await Task.detached(operation: { StartupScanner.remove(item) }).value {
            errors.append(error)
        } else {
            startupItems.removeAll { $0.id == item.id }
        }
    }

    // MARK: Apps

    func scanApps() async {
        appsPhase = .scanning("Finding apps…")
        let report = reporter(\.appsPhase)
        apps = await Task.detached(priority: .userInitiated) {
            AppScanner.scanApps(progress: report)
        }.value
        appsPhase = .ready
    }

    func leftovers(for app: InstalledApp) async -> [CleanableItem] {
        await Task.detached(priority: .userInitiated) { AppScanner.leftovers(for: app) }.value
    }

    /// Removes the app bundle and the chosen leftovers. Always goes to the Trash so it can be undone.
    func uninstall(_ app: InstalledApp, leftovers: [CleanableItem]) async -> Bool {
        let bundle = CleanableItem(url: app.url, name: app.name, size: app.size, isSelected: true)
        let result = await Task.detached {
            Cleaner.remove([bundle] + leftovers.filter(\.isSelected), permanently: false)
        }.value
        errors += result.failures
        let removed = result.removed.contains(app.url)
        if removed { withAnimation(.snappy) { apps.removeAll { $0.url == app.url } } }
        return removed
    }

    // MARK: Trash

    func scanTrash() async {
        trashPhase = .scanning("Measuring Trash…")
        trash = await Task.detached { TrashScanner.scan() }.value
        trashPhase = .ready
    }

    func emptyTrash() async {
        let before = trash?.size ?? 0
        trashPhase = .cleaning
        if let error = await Task.detached(operation: { TrashScanner.empty() }).value {
            errors.append(error)
        }
        trash = await Task.detached { TrashScanner.scan() }.value
        trashPhase = .done(freed: max(0, before - (trash?.size ?? 0)))
    }

    // MARK: Shared

    private func remove(_ items: [CleanableItem]) async -> Cleaner.Result {
        let permanently = deletePermanently
        let result = await Task.detached(priority: .userInitiated) {
            Cleaner.remove(items, permanently: permanently)
        }.value
        errors += result.failures
        return result
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
