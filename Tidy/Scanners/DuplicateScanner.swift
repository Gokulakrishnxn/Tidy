import CryptoKit
import Foundation

struct DuplicateGroup: Identifiable, Sendable {
    let id = UUID()
    let hash: String
    var files: [CleanableItem]

    var fileSize: Int64 { files.first?.size ?? 0 }
    /// Space reclaimed if every selected copy is removed.
    var selectedSize: Int64 { files.filter(\.isSelected).reduce(0) { $0 + $1.size } }
    var wastedSize: Int64 { fileSize * Int64(max(0, files.count - 1)) }
}

enum DuplicateScanner {
    /// Finds identical files in the home folder: group by size, then by a hash of the
    /// first 64 KB, then by a full SHA-256. The oldest copy in each group is kept.
    static func scan(minSize: Int64 = 1_000_000, progress: @Sendable (String) -> Void) -> [DuplicateGroup] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: Paths.home,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        struct Candidate { let url: URL; let size: Int64; let modified: Date? }
        var bySize: [Int64: [Candidate]] = [:]
        var visited = 0
        let skip: Set<String> = [Paths.library.path, Paths.trash.path]

        while let url = enumerator.nextObject() as? URL {
            if skip.contains(url.path) { enumerator.skipDescendants(); continue }
            visited += 1
            if visited % 500 == 0 { progress("Indexed \(visited.formatted()) files…") }
            guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true,
                  let size = v.fileSize, Int64(size) >= minSize else { continue }
            bySize[Int64(size), default: []].append(Candidate(url: url, size: Int64(size), modified: v.contentModificationDate))
        }

        let sizeGroups = bySize.values.filter { $0.count > 1 }
        var groups: [DuplicateGroup] = []
        for (i, sameSize) in sizeGroups.enumerated() {
            if i % 10 == 0 { progress("Comparing contents · \(i + 1) of \(sizeGroups.count) groups") }
            let byPrefix = Dictionary(grouping: sameSize) { hash($0.url, limit: 64 * 1024) ?? UUID().uuidString }
            for partial in byPrefix.values where partial.count > 1 {
                let byFull = Dictionary(grouping: partial) { hash($0.url, limit: nil) ?? UUID().uuidString }
                for (digest, matches) in byFull where matches.count > 1 {
                    let sorted = matches.sorted { ($0.modified ?? .distantPast) < ($1.modified ?? .distantPast) }
                    let files = sorted.enumerated().map { index, c in
                        CleanableItem(url: c.url, name: c.url.lastPathComponent, size: c.size,
                                      isSelected: index > 0, lastAccess: c.modified)
                    }
                    groups.append(DuplicateGroup(hash: digest, files: files))
                }
            }
        }
        return groups.sorted { $0.wastedSize > $1.wastedSize }
    }

    private static func hash(_ url: URL, limit: Int?) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        let chunk = 1 << 20
        while remaining > 0 {
            let data = (try? handle.read(upToCount: min(chunk, remaining))) ?? nil
            guard let data, !data.isEmpty else { break }
            hasher.update(data: data)
            remaining -= data.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
