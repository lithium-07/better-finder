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
    private let onResults: ([FileItem]) -> Void

    init(queryString: String, scope: URL, onFailure: @escaping (String) -> Void, onResults: @escaping ([FileItem]) -> Void) {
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
