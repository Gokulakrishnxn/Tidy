import Foundation

enum LargeFileScanner {
    static let oldThreshold: TimeInterval = 365 * 24 * 3600

    /// Walks the home folder (skipping ~/Library, hidden files and inside packages)
    /// and returns files at least `minSize` bytes, largest first.
    static func scan(minSize: Int64, progress: @Sendable (String) -> Void) -> [CleanableItem] {
        let keys: Set<URLResourceKey> = [
            .isRegularFileKey, .isDirectoryKey, .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey, .contentAccessDateKey,
        ]
        let skip: Set<String> = [Paths.library.path, Paths.trash.path]

        guard let enumerator = FileManager.default.enumerator(
            at: Paths.home,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        var results: [CleanableItem] = []
        var visited = 0

        while let url = enumerator.nextObject() as? URL {
            if skip.contains(url.path) {
                enumerator.skipDescendants()
                continue
            }
            visited += 1
            if visited % 400 == 0 {
                progress("Checked \(visited.formatted()) files · \(url.deletingLastPathComponent().path.abbreviatingHome)")
            }
            guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            let size = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            guard size >= minSize else { continue }
            results.append(CleanableItem(
                url: url,
                name: url.lastPathComponent,
                size: size,
                isSelected: false,
                lastAccess: v.contentAccessDate
            ))
        }
        return results.sorted { $0.size > $1.size }
    }

    static func isOld(_ item: CleanableItem) -> Bool {
        guard let date = item.lastAccess else { return false }
        return Date().timeIntervalSince(date) > oldThreshold
    }
}
