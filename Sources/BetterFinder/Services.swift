import AppKit
import BetterFinderCore
import CoreServices
import Foundation

/// A live Spotlight query built on CoreServices' MDQuery.
///
/// MDQuery is used instead of NSMetadataQuery because it can prefetch attributes in bulk:
/// reading ~50k results takes ~0.2s here versus ~100s through NSMetadataItem.
/// Results are re-delivered (on a background queue) whenever Spotlight reports changes.
final class SpotlightSearch {
    static let attributes = [
        "kMDItemContentTypeTree", "kMDItemFSSize", "kMDItemFSCreationDate", "kMDItemFSContentChangeDate",
        "kMDItemLastUsedDate", "kMDItemDateAdded", "kMDItemDownloadedDate", "kMDItemWhereFroms",
    ]

    private let onFailure: (String) -> Void
    private let scope: URL
    private let query: MDQuery?
    private let queue = DispatchQueue(label: "BetterFinder.spotlight", qos: .userInitiated)
    private var tokens: [NSObjectProtocol] = []
    private let onCollect: (Int) -> Void
    private let onResults: ([FileItem]) -> Void

    init(queryString: String, scope: URL, onCollect: @escaping (Int) -> Void = { _ in },
         onFailure: @escaping (String) -> Void, onResults: @escaping ([FileItem]) -> Void) {
        self.onCollect = onCollect
        self.scope = scope
        self.onFailure = onFailure
        self.onResults = onResults
        query = MDQueryCreate(kCFAllocatorDefault, queryString as CFString, Self.attributes as CFArray, nil)
        guard let query else { return }
        MDQuerySetSearchScope(query, [scope.path] as CFArray, 0)
        MDQuerySetDispatchQueue(query, queue)
        let center = NotificationCenter.default
        for name in [kMDQueryDidFinishNotification, kMDQueryDidUpdateNotification].compactMap({ $0 }) {
            tokens.append(center.addObserver(forName: Notification.Name(name as String), object: query, queue: nil) {
                [weak self] _ in self?.collect()
            })
        }
    }

    func start() {
        guard let query else {
            onFailure("Spotlight could not parse this query.")
            return
        }
        queue.async {
            guard FileManager.default.isReadableFile(atPath: self.scope.path) else {
                self.onFailure("Search location is unavailable. Check Files and Folders permissions.")
                return
            }
            if !MDQueryExecute(query, CFOptionFlags(kMDQueryWantsUpdates.rawValue)) { self.onFailure("Spotlight could not start. Check indexing and folder access.") }
        }
    }

    func stop() {
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens = []
        if let query { queue.async { MDQueryStop(query) } }
    }

    private func collect() {
        guard let query else { return }
        MDQueryDisableUpdates(query)
        defer { MDQueryEnableUpdates(query) }
        let count = MDQueryGetResultCount(query)
        onCollect(count)
        var items: [FileItem] = []
        items.reserveCapacity(count)
        for index in 0..<count {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let mdItem = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(mdItem, kMDItemPath) as? String else { continue }
            func value(_ key: String) -> AnyObject? {
                MDQueryGetAttributeValueOfResultAtIndex(query, key as CFString, index)
                    .map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() }
            }
            let tree = value("kMDItemContentTypeTree") as? [String] ?? []
            let isPackage = tree.contains("com.apple.package")
            let isDirectory = isPackage || tree.contains("public.folder") || tree.contains("public.directory")
            items.append(FileItem(
                url: URL(fileURLWithPath: path, isDirectory: isDirectory),
                isDirectory: isDirectory,
                isPackage: isPackage,
                size: (value("kMDItemFSSize") as? NSNumber)?.int64Value,
                created: value("kMDItemFSCreationDate") as? Date,
                modified: value("kMDItemFSContentChangeDate") as? Date,
                lastOpened: value("kMDItemLastUsedDate") as? Date,
                added: value("kMDItemDateAdded") as? Date,
                downloaded: (value("kMDItemDownloadedDate") as? Date) ?? (value("kMDItemDownloadedDate") as? [Date])?.max(),
                whereFrom: (value("kMDItemWhereFroms") as? [String])?.first
            ))
        }
        onResults(items)
    }
}

/// Spotlight query strings (the `mdfind` syntax).
enum SpotlightQueries {
    static func recents(_ kind: RecentsKind, since: Date?) -> String {
        guard let since else {
            return "(kMDItemFSName == \"*\")"
        }
        let seconds = max(0, Int(Date().timeIntervalSince(since)))
        return kind.spotlightKeys.map { "(\($0) >= $time.now(-\(seconds)))" }.joined(separator: " || ")
    }

    /// The name-like parts of a search go to Spotlight; the rest is applied locally.
    static func search(_ query: SearchQuery, contents: Bool) -> String {
        var parts: [String] = []
        for term in query.terms {
            let t = escape(term)
            parts.append(contents
                ? "(kMDItemFSName == \"*\(t)*\"cd || kMDItemTextContent == \"\(t)*\"cdw)"
                : "(kMDItemFSName == \"*\(t)*\"cd)")
        }
        var extensions = query.extensions
        for category in query.categories { extensions.formUnion(FileCategory.extensions(for: category)) }
        var alternatives = extensions.sorted().map { "kMDItemFSName == \"*.\(escape($0))\"c" }
        if query.categories.contains(.folder) { alternatives.append("kMDItemContentType == \"public.folder\"") }
        if query.categories.contains(.application) {
            alternatives.append("kMDItemContentType == \"com.apple.application-bundle\"")
        }
        if !alternatives.isEmpty { parts.append("(" + alternatives.joined(separator: " || ") + ")") }
        if parts.isEmpty { parts.append("(kMDItemFSName == \"*\")") }
        return parts.joined(separator: " && ")
    }

    private static func escape(_ s: String) -> String {
        var out = ""
        for c in s {
            if c == "\\" || c == "\"" || c == "*" { out.append("\\") }
            out.append(c)
        }
        return out
    }
}

enum FolderLoader {
    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey,
        .addedToDirectoryDateKey,
    ]

    static func load(_ folder: URL) throws -> [FileItem] {
        let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [])
        return urls.map { url in
            let v = try? url.resourceValues(forKeys: Set(keys))
            let isDirectory = v?.isDirectory ?? false
            return FileItem(
                url: url,
                isDirectory: isDirectory,
                isPackage: v?.isPackage ?? false,
                size: isDirectory ? nil : v?.fileSize.map(Int64.init),
                created: v?.creationDate,
                modified: v?.contentModificationDate,
                lastOpened: nil,
                added: v?.addedToDirectoryDate,
                downloaded: nil,
                whereFrom: nil
            )
        }
    }
}

/// Fires when entries are added, removed or renamed in a folder.
final class FolderWatcher {
    private let source: DispatchSourceFileSystemObject

    init?(url: URL, onChange: @escaping () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .rename, .delete, .link], queue: .main)
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(fd) }
        source.resume()
    }

    deinit { source.cancel() }
}

@MainActor
final class IconCache {
    static let shared = IconCache()
    private let cache = NSCache<NSString, NSImage>()

    func icon(for item: FileItem) -> NSImage {
        let ext = FileCategory.fileExtension(of: item.name)
        // Folders and apps can have custom icons; plain files share one icon per extension.
        let key = (item.isDirectory || ext.isEmpty ? item.path : "ext:" + ext) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let image = NSWorkspace.shared.icon(forFile: item.path)
        image.size = NSSize(width: 32, height: 32)
        cache.setObject(image, forKey: key)
        return image
    }
}

enum FileNaming {
    /// "name.ext", then "name 2.ext", "name 3.ext"… until free.
    static func unique(_ name: String, in folder: URL, suffix: String = "") -> URL {
        let base = (name as NSString).deletingPathExtension + suffix
        let ext = (name as NSString).pathExtension
        func make(_ b: String) -> URL { folder.appendingPathComponent(ext.isEmpty ? b : b + "." + ext) }
        var candidate = make(base)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = make("\(base) \(n)")
            n += 1
        }
        return candidate
    }
}
