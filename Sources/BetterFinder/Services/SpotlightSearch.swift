import BetterFinderCore
import CoreServices
import Foundation

/// One delivery of results. `sequence` increases with every delivery from the same query, so the
/// receiver can drop a snapshot that arrives after a newer one (main-actor tasks are not FIFO).
struct SpotlightSnapshot: Sendable {
    let items: [FileItem]
    /// What changed since the previous snapshot, or nil after a full read (or too many changes):
    /// the receiver must then treat the snapshot as new.
    let changes: [ItemChange]?
    let sequence: Int
    let sinceStart: TimeInterval
    let collectSeconds: TimeInterval
}

/// A live Spotlight query built on CoreServices' MDQuery.
///
/// MDQuery is used instead of NSMetadataQuery because it can prefetch attributes in bulk:
/// reading ~64k results takes ~0.5 s here versus ~100 s through NSMetadataItem.
///
/// After the first full read, updates are applied incrementally: Spotlight reports added,
/// changed (including renamed) and removed items, keeping each item's identity, so only those
/// items are read. Results are published at most once per `updateInterval`, and not at all
/// while paused (the app is in the background); resuming publishes once if anything changed.
final class SpotlightSearch {
    static let attributes = [
        "kMDItemContentTypeTree", "kMDItemFSSize", "kMDItemFSCreationDate", "kMDItemFSContentChangeDate",
        "kMDItemLastUsedDate", "kMDItemDateAdded", "kMDItemDownloadedDate", "kMDItemWhereFroms",
    ]
    static let updateInterval: TimeInterval = 3

    private let onFailure: (String) -> Void
    private let scopes: [URL]
    private let query: MDQuery?
    private let queue = DispatchQueue(label: "BetterFinder.spotlight", qos: .userInitiated)
    private var tokens: [NSObjectProtocol] = []
    private let onResults: (SpotlightSnapshot) -> Void
    private let onCollect: (Int) -> Void
    private let started = Date()

    // State below is only touched on `queue`.
    private var sequence = 0
    /// Current results keyed by the MDItem's identity, which survives renames and removals
    /// (a removed item no longer has a path).
    private var items = KeyedList<ObjectIdentifier, FileItem>()
    private var lastPublish = Date.distantPast
    private var publishScheduled = false
    private var dirty = false
    private var paused = false
    private var lastReadSeconds: TimeInterval = 0
    /// Changes since the last publish; nil after a full read or too many changes to track.
    private var pendingChanges: [ItemChange]? = []
    private static let maxTrackedChanges = 500

    convenience init(queryString: String, scope: URL, onCollect: @escaping (Int) -> Void = { _ in },
                     onFailure: @escaping (String) -> Void, onResults: @escaping (SpotlightSnapshot) -> Void) {
        self.init(queryString: queryString, scopes: [scope], onCollect: onCollect, onFailure: onFailure, onResults: onResults)
    }

    /// An empty `scopes` list delivers one empty snapshot: no folder can contain a match.
    init(queryString: String, scopes: [URL], onCollect: @escaping (Int) -> Void = { _ in },
         onFailure: @escaping (String) -> Void, onResults: @escaping (SpotlightSnapshot) -> Void) {
        self.onCollect = onCollect
        self.scopes = scopes
        self.onFailure = onFailure
        self.onResults = onResults
        query = MDQueryCreate(kCFAllocatorDefault, queryString as CFString, Self.attributes as CFArray, nil)
        guard let query else { return }
        MDQuerySetSearchScope(query, scopes.map(\.path) as CFArray, 0)
        MDQuerySetDispatchQueue(query, queue)
        let center = NotificationCenter.default
        if let finish = kMDQueryDidFinishNotification {
            tokens.append(center.addObserver(forName: Notification.Name(finish as String), object: query, queue: nil) {
                [weak self] _ in self?.readAll()
            })
        }
        if let update = kMDQueryDidUpdateNotification {
            tokens.append(center.addObserver(forName: Notification.Name(update as String), object: query, queue: nil) {
                [weak self] note in self?.apply(note.userInfo)
            })
        }
    }

    func start() {
        guard let query else {
            onFailure("Spotlight could not parse this query.")
            return
        }
        queue.async {
            if self.scopes.isEmpty {
                self.onResults(SpotlightSnapshot(items: [], changes: nil, sequence: 1, sinceStart: 0, collectSeconds: 0))
                return
            }
            guard self.scopes.contains(where: { FileManager.default.isReadableFile(atPath: $0.path) }) else {
                self.onFailure("Search location is unavailable. Check Files and Folders permissions.")
                return
            }
            if !MDQueryExecute(query, CFOptionFlags(kMDQueryWantsUpdates.rawValue)) {
                self.onFailure("Spotlight could not start. Check indexing and folder access.")
            }
        }
    }

    func stop() {
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens = []
        if let query { queue.async { MDQueryStop(query) } }
    }

    func setPaused(_ value: Bool) {
        queue.async {
            guard self.paused != value else { return }
            self.paused = value
            if !value && self.dirty { self.schedulePublish() }
        }
    }

    // MARK: Reading

    /// The first full read, using bulk-prefetched attributes.
    private func readAll() {
        guard let query else { return }
        MDQueryDisableUpdates(query)
        defer { MDQueryEnableUpdates(query) }
        let count = MDQueryGetResultCount(query)
        let readStarted = Date()
        onCollect(count)
        var fresh = KeyedList<ObjectIdentifier, FileItem>()
        fresh.reserveCapacity(count)
        for index in 0..<count {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let mdItem = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            let item = Self.makeItem(mdItem) { key in
                MDQueryGetAttributeValueOfResultAtIndex(query, key as CFString, index)
                    .map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() }
            }
            if let item { fresh.set(item, for: ObjectIdentifier(mdItem)) }
        }
        items = fresh
        pendingChanges = nil
        lastReadSeconds = Date().timeIntervalSince(readStarted)
        publish()
    }

    /// Applies one update notification. Falls back to a full read if it carries no item lists.
    private func apply(_ info: [AnyHashable: Any]?) {
        func list(_ key: CFString?) -> [MDItem]? {
            guard let key, let objects = info?[key as String] as? [AnyObject] else { return nil }
            return objects.map { unsafeBitCast($0, to: MDItem.self) }
        }
        let added = list(kMDQueryUpdateAddedItems)
        let changed = list(kMDQueryUpdateChangedItems)
        let removed = list(kMDQueryUpdateRemovedItems)
        guard added != nil || changed != nil || removed != nil else {
            dirty = true
            readAll()
            return
        }
        let readStarted = Date()
        // Spotlight also reports metadata BetterFinder doesn't read (it can do so every few seconds
        // for busy files), so publish only when one of our items actually changed.
        var anyChange = false
        func record(_ old: FileItem?, _ new: FileItem?) {
            anyChange = true
            guard var changes = pendingChanges, changes.count < Self.maxTrackedChanges else {
                pendingChanges = nil
                return
            }
            pendingChanges = nil  // release the buffer so the append doesn't copy it
            changes.append(ItemChange(old: old, new: new))
            pendingChanges = changes
        }
        for mdItem in removed ?? [] {
            let key = ObjectIdentifier(mdItem)
            guard let old = items[key] else { continue }
            items.remove(key)
            record(old, nil)
        }
        for mdItem in (added ?? []) + (changed ?? []) {
            let key = ObjectIdentifier(mdItem)
            let values = MDItemCopyAttributes(mdItem, Self.attributes as CFArray) as? [String: AnyObject] ?? [:]
            let old = items[key]
            if let item = Self.makeItem(mdItem, value: { values[$0] }) {
                guard old != item else { continue }
                items.set(item, for: key)
                record(old, item)
            } else if let old {
                items.remove(key)
                record(old, nil)
            }
        }
        lastReadSeconds = Date().timeIntervalSince(readStarted)
        guard anyChange else { return }
        dirty = true
        schedulePublish()
    }

    // MARK: Publishing

    private func schedulePublish() {
        guard !paused, !publishScheduled else { return }
        let wait = max(0, Self.updateInterval - Date().timeIntervalSince(lastPublish))
        publishScheduled = true
        queue.asyncAfter(deadline: .now() + wait) { [weak self] in
            guard let self else { return }
            self.publishScheduled = false
            if !self.paused && self.dirty { self.publish() }
        }
    }

    private func publish() {
        dirty = false
        lastPublish = Date()
        sequence += 1
        let changes = pendingChanges
        pendingChanges = []
        onResults(SpotlightSnapshot(items: items.values, changes: changes, sequence: sequence,
                                    sinceStart: Date().timeIntervalSince(started), collectSeconds: lastReadSeconds))
    }

    private static func makeItem(_ mdItem: MDItem, value: (String) -> AnyObject?) -> FileItem? {
        guard var path = MDItemCopyAttribute(mdItem, kMDItemPath) as? String else { return nil }
        path.makeContiguousUTF8()  // native UTF-8 before URL work; bridged strings are slow
        let tree = value("kMDItemContentTypeTree") as? [String] ?? []
        let isPackage = tree.contains("com.apple.package")
        let isDirectory = isPackage || tree.contains("public.folder") || tree.contains("public.directory")
        return FileItem(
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
        )
    }
}
