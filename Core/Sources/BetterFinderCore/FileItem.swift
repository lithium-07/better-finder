import Foundation

/// A file or folder with the dates BetterFinder cares about. Built from Spotlight or the file system.
public struct FileItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public let isPackage: Bool
    public let size: Int64?
    public let created: Date?
    public let modified: Date?
    public let lastOpened: Date?
    public let added: Date?
    public let downloaded: Date?
    public let whereFrom: String?
    public let category: FileCategory

    public init(
        url: URL,
        isDirectory: Bool,
        isPackage: Bool,
        size: Int64?,
        created: Date?,
        modified: Date?,
        lastOpened: Date?,
        added: Date?,
        downloaded: Date?,
        whereFrom: String?
    ) {
        self.url = url.standardizedFileURL
        self.name = url.lastPathComponent
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.size = size
        self.created = created
        self.modified = modified
        self.lastOpened = lastOpened
        self.added = added
        self.downloaded = downloaded
        self.whereFrom = whereFrom
        self.category = FileCategory.classify(name: url.lastPathComponent, isDirectory: isDirectory, isPackage: isPackage)
    }

    public var path: String { url.path }
    public var parentURL: URL { url.deletingLastPathComponent() }

    /// Treat packages (apps, .key, .photoslibrary) as single files.
    public var isBrowsableFolder: Bool { isDirectory && !isPackage }
}

extension URL {
    /// True when `self` is `ancestor` or lies beneath it.
    public func isInside(_ ancestor: URL) -> Bool {
        let mine = standardizedFileURL.pathComponents
        let theirs = ancestor.standardizedFileURL.pathComponents
        return mine.count >= theirs.count && Array(mine.prefix(theirs.count)) == theirs
    }

    /// Path with the home directory shown as `~`.
    public func abbreviatedPath(home: URL) -> String {
        let p = standardizedFileURL.path
        let h = home.standardizedFileURL.path
        if p == h { return "~" }
        if p.hasPrefix(h + "/") { return "~" + p.dropFirst(h.count) }
        return p
    }
}
