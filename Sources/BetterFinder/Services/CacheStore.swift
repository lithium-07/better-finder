import BetterFinderCore
import Foundation

/// Reads and writes the Recents cache in ~/Library/Application Support/BetterFinder/Cache.
enum CacheStore {
    static var url: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("BetterFinder/Cache/recents.json")
    }

    /// An unreadable or outdated cache is deleted and replaced by an empty one.
    static func load() -> RecentsCache {
        guard let data = try? Data(contentsOf: url) else { return RecentsCache() }
        if let cache = RecentsCache.decode(data) { return cache }
        try? FileManager.default.removeItem(at: url)
        return RecentsCache()
    }

    static func save(_ cache: RecentsCache) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? cache.encoded().write(to: url, options: .atomic)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: url)
    }

    static var size: Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
    }
}
