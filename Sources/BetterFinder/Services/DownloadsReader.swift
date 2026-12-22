import BetterFinderCore
import Foundation

/// Reads the top level of ~/Downloads directly, so a new download appears in Recents before
/// Spotlight has indexed it. Bounded: one level, at most `limit` newest entries. Never reports
/// an opened date (opens come only from Spotlight).
enum DownloadsReader {
    static let limit = 2_000
    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey,
        .addedToDirectoryDateKey,
    ]

    static func read(_ downloads: URL, since cutoff: Date?) -> [FileItem] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: downloads, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return [] }
        var items: [FileItem] = []
        for url in urls {
            guard let v = try? url.resourceValues(forKeys: keys) else { continue }
            let added = v.addedToDirectoryDate ?? v.creationDate
            if let cutoff, let added, added < cutoff { continue }
            let isDirectory = v.isDirectory ?? false
            items.append(FileItem(
                url: url, isDirectory: isDirectory, isPackage: v.isPackage ?? false,
                size: isDirectory ? nil : v.fileSize.map(Int64.init), created: v.creationDate,
                modified: v.contentModificationDate, lastOpened: nil, added: added, downloaded: nil, whereFrom: nil))
        }
        items.sort { ($0.added ?? .distantPast) > ($1.added ?? .distantPast) }
        return Array(items.prefix(limit))
    }
}
