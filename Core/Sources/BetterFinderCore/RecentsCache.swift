import Foundation

extension FileItem: Codable {
    private enum CodingKeys: String, CodingKey {
        case path, isDirectory, isPackage, size, created, modified, lastOpened, added, downloaded, whereFrom
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let isDirectory = try c.decode(Bool.self, forKey: .isDirectory)
        self.init(
            url: URL(fileURLWithPath: try c.decode(String.self, forKey: .path), isDirectory: isDirectory),
            isDirectory: isDirectory,
            isPackage: try c.decode(Bool.self, forKey: .isPackage),
            size: try c.decodeIfPresent(Int64.self, forKey: .size),
            created: try c.decodeIfPresent(Date.self, forKey: .created),
            modified: try c.decodeIfPresent(Date.self, forKey: .modified),
            lastOpened: try c.decodeIfPresent(Date.self, forKey: .lastOpened),
            added: try c.decodeIfPresent(Date.self, forKey: .added),
            downloaded: try c.decodeIfPresent(Date.self, forKey: .downloaded),
            whereFrom: try c.decodeIfPresent(String.self, forKey: .whereFrom))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(path, forKey: .path)
        try c.encode(isDirectory, forKey: .isDirectory)
        try c.encode(isPackage, forKey: .isPackage)
        try c.encodeIfPresent(size, forKey: .size)
        try c.encodeIfPresent(created, forKey: .created)
        try c.encodeIfPresent(modified, forKey: .modified)
        try c.encodeIfPresent(lastOpened, forKey: .lastOpened)
        try c.encodeIfPresent(added, forKey: .added)
        try c.encodeIfPresent(downloaded, forKey: .downloaded)
        try c.encodeIfPresent(whereFrom, forKey: .whereFrom)
    }
}

public struct CachedEntry: Codable, Sendable {
    public let item: FileItem
    public let date: Date?
    public let groupCount: Int?

    public init(item: FileItem, date: Date?, groupCount: Int?) {
        self.item = item
        self.date = date
        self.groupCount = groupCount
    }
}

/// The last rows shown for each Recents view, so the window has something to show the moment it
/// opens or switches view while the live query runs. A convenience only: it is always replaced
/// by live results, discarded when unreadable or from another format version, and never the
/// source of truth.
public struct RecentsCache: Codable, Sendable {
    public static let currentVersion = 1
    public var version = RecentsCache.currentVersion
    public var views: [String: [CachedEntry]] = [:]

    public init() {}

    /// nil for corrupt, empty or older-format data; callers then delete the file and start fresh.
    public static func decode(_ data: Data) -> RecentsCache? {
        guard let cache = try? JSONDecoder().decode(RecentsCache.self, from: data),
              cache.version == currentVersion else { return nil }
        return cache
    }

    public func encoded() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    public func removing(under revoked: [URL]) -> RecentsCache {
        guard !revoked.isEmpty else { return self }
        let paths = revoked.map { $0.standardizedFileURL.path }
        var copy = self
        copy.views = views.mapValues { entries in
            entries.filter { entry in !paths.contains { entry.item.isInside(path: $0) } }
        }
        return copy
    }
}
