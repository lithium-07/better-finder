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
    /// Standardized path and its parent, stored once: filtering compares these strings instead of
    /// re-normalizing URLs (that alone cost ~1 s per 64k items).
    public let path: String
    public let parentPath: String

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
        // Paths from Spotlight arrive as bridged NSStrings; make them native UTF-8 once so the
        // many comparisons and hashes during filtering avoid the slow bridged-string path.
        var name = url.lastPathComponent
        name.makeContiguousUTF8()
        self.name = name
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
        var path = self.url.path
        path.makeContiguousUTF8()
        var parentPath = (path as NSString).deletingLastPathComponent
        parentPath.makeContiguousUTF8()
        self.path = path
        self.parentPath = parentPath
    }

    /// True when this item is `ancestor` or lies beneath it (`ancestor` must be a standardized path).
    public func isInside(path ancestor: String) -> Bool {
        PathString.isInside(path, ancestor)
    }
    public var parentURL: URL { url.deletingLastPathComponent() }

    /// Treat packages (apps, .key, .photoslibrary) as single files.
    public var isBrowsableFolder: Bool { isDirectory && !isPackage }
}

extension URL {
    /// True when `self` is `ancestor` or lies beneath it.
    public func isInside(_ ancestor: URL) -> Bool {
        PathString.isInside(standardizedFileURL.path, ancestor.standardizedFileURL.path)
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

/// Path comparisons on standardized path strings.
public enum PathString {
    public static func isInside(_ path: String, _ ancestor: String) -> Bool {
        if ancestor == "/" { return path.hasPrefix("/") }
        var a = ancestor.utf8[...]
        if a.last == UInt8(ascii: "/") { a = a.dropLast() }
        let p = path.utf8
        guard p.starts(with: a) else { return false }
        let rest = p.dropFirst(a.count)
        return rest.isEmpty || rest.first == UInt8(ascii: "/")
    }

    /// Number of components, not counting the root: "/Users/me" → 2.
    public static func depth(_ path: String) -> Int {
        path.split(separator: "/").count
    }
}
