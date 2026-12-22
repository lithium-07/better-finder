import Foundation

/// A file or folder with the dates BetterFinder cares about. Built from Spotlight or the file system.
///
/// Recents can hold 60,000+ of these, several times over (the Spotlight reader, the model, the merged
/// list), so the stored layout is compact: dates and size are plain numbers with a "none" marker, the
/// URL is built on demand, and the parent path is a slice of `path` rather than a second string.
public struct FileItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public var url: URL { URL(fileURLWithPath: path, isDirectory: isDirectory) }
    public let name: String
    /// Standardized path, stored once as native UTF-8: filtering compares these strings instead of
    /// re-normalizing URLs (that alone cost ~1 s per 64k items).
    public let path: String
    public let whereFrom: String?
    private let parentEnd: Int32
    public let isDirectory: Bool
    public let isPackage: Bool
    public let category: FileCategory
    private let sizeValue: Int64
    private let createdValue: Double
    private let modifiedValue: Double
    private let lastOpenedValue: Double
    private let addedValue: Double
    private let downloadedValue: Double

    public var size: Int64? { sizeValue < 0 ? nil : sizeValue }
    public var created: Date? { Self.date(createdValue) }
    public var modified: Date? { Self.date(modifiedValue) }
    public var lastOpened: Date? { Self.date(lastOpenedValue) }
    public var added: Date? { Self.date(addedValue) }
    public var downloaded: Date? { Self.date(downloadedValue) }
    /// The folder containing this item.
    public var parentPath: String {
        parentEnd == 0 ? "/" : String(path.utf8.prefix(Int(parentEnd)))!
    }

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
        let url = url.standardizedFileURL
        // Paths from Spotlight arrive as bridged NSStrings; make them native UTF-8 once so the
        // many comparisons and hashes during filtering avoid the slow bridged-string path.
        var name = url.lastPathComponent
        name.makeContiguousUTF8()
        self.name = name
        var path = url.path
        path.makeContiguousUTF8()
        self.path = path
        self.parentEnd = Int32(path.utf8.lastIndex(of: UInt8(ascii: "/")).map { path.utf8.distance(from: path.utf8.startIndex, to: $0) } ?? 0)
        self.whereFrom = whereFrom
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.category = FileCategory.classify(name: name, isDirectory: isDirectory, isPackage: isPackage)
        self.sizeValue = size.map { max($0, 0) } ?? -1
        self.createdValue = Self.number(created)
        self.modifiedValue = Self.number(modified)
        self.lastOpenedValue = Self.number(lastOpened)
        self.addedValue = Self.number(added)
        self.downloadedValue = Self.number(downloaded)
    }

    /// `-infinity` marks a missing date (unlike NaN it equals itself, so Hashable stays correct).
    private static func number(_ date: Date?) -> Double { date?.timeIntervalSinceReferenceDate ?? -.infinity }
    private static func date(_ value: Double) -> Date? {
        value == -.infinity ? nil : Date(timeIntervalSinceReferenceDate: value)
    }

    /// True when this item is `ancestor` or lies beneath it (`ancestor` must be a standardized path).
    public func isInside(path ancestor: String) -> Bool {
        PathString.isInside(path, ancestor)
    }
    /// True when the item sits directly in `folder` (a standardized path). Allocation-free.
    public func isDirectChild(of folder: String) -> Bool {
        if folder == "/" { return parentEnd == 0 && path != "/" }
        return Int(parentEnd) == folder.utf8.count && path.utf8.starts(with: folder.utf8)
    }
    public var parentURL: URL { URL(fileURLWithPath: parentPath, isDirectory: true) }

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
