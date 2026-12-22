import Foundation

/// Searches a folder by walking it, for places Spotlight doesn't index (many external drives,
/// network volumes, Spotlight-excluded folders). Bounded, and never reads file contents, so it
/// can't trigger iCloud downloads. Skips hidden items and the insides of bundles.
public enum DirectSearch {
    public struct Result: Sendable {
        public var items: [FileItem]
        /// Entries examined before stopping.
        public var scanned: Int
        /// True when the walk stopped at `limit` or the time budget.
        public var truncated: Bool
    }

    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey,
        .addedToDirectoryDateKey,
    ]

    public static func run(_ query: SearchQuery, in folder: URL, limit: Int = 50_000, timeBudget: TimeInterval = 5,
                           isCancelled: () -> Bool = { false }) -> Result {
        let started = Date()
        var result = Result(items: [], scanned: 0, truncated: false)
        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return result }
        for case let url as URL in walker {
            if result.scanned >= limit || Date().timeIntervalSince(started) > timeBudget {
                result.truncated = true
                break
            }
            if result.scanned % 512 == 0 && isCancelled() { break }
            result.scanned += 1
            let v = try? url.resourceValues(forKeys: Set(keys))
            let isDirectory = v?.isDirectory ?? false
            let item = FileItem(
                url: url, isDirectory: isDirectory, isPackage: v?.isPackage ?? false,
                size: isDirectory ? nil : v?.fileSize.map(Int64.init), created: v?.creationDate,
                modified: v?.contentModificationDate, lastOpened: nil, added: v?.addedToDirectoryDate,
                downloaded: nil, whereFrom: nil)
            if query.matches(item) { result.items.append(item) }
        }
        return result
    }
}
