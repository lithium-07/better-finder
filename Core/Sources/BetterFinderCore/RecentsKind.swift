import Foundation

/// The recents views. Each answers "when did *this* happen to the file?"
public enum RecentsKind: String, CaseIterable, Codable, Hashable, Sendable, Identifiable {
    case activity, opened, downloaded, edited, created

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .activity: "All Activity"
        case .opened: "Opened"
        case .downloaded: "Downloaded"
        case .edited: "Edited"
        case .created: "Created"
        }
    }

    /// Heading for the date column.
    public var dateTitle: String {
        switch self {
        case .activity: "Last Activity"
        case .opened: "Opened"
        case .downloaded: "Downloaded"
        case .edited: "Modified"
        case .created: "Created"
        }
    }

    public var symbol: String {
        switch self {
        case .activity: "clock"
        case .opened: "doc.text"
        case .downloaded: "arrow.down.circle"
        case .edited: "pencil"
        case .created: "plus.circle"
        }
    }

    /// Spotlight attributes whose dates feed this view.
    public var spotlightKeys: [String] {
        switch self {
        case .activity:
            ["kMDItemLastUsedDate", "kMDItemDownloadedDate", "kMDItemDateAdded", "kMDItemFSContentChangeDate", "kMDItemFSCreationDate"]
        case .opened: ["kMDItemLastUsedDate"]
        case .downloaded: ["kMDItemDownloadedDate", "kMDItemDateAdded", "kMDItemFSCreationDate"]
        case .edited: ["kMDItemFSContentChangeDate"]
        case .created: ["kMDItemFSCreationDate"]
        }
    }

    /// Folders appear in "opened" and "downloaded" (an unzipped download is a folder);
    /// elsewhere a folder's dates change whenever a child does, which is noise.
    public var includesFolders: Bool { self == .opened || self == .downloaded }

    public func relevantDate(for item: FileItem, home: URL) -> Date? {
        switch self {
        case .opened: return item.lastOpened
        case .edited: return item.modified
        case .created: return item.created
        case .downloaded:
            if let downloaded = item.downloaded { return downloaded }
            if item.whereFrom != nil { return item.added ?? item.created }
            // Only things saved straight into ~/Downloads count; the insides of unzipped folders don't.
            if item.isDirectChild(of: DownloadsFolder.path(home: home)) {
                return item.added ?? item.created
            }
            return nil
        case .activity:
            return latestEvent(for: item, home: home)?.date
        }
    }

    public func latestEvent(for item: FileItem, home: URL) -> (label: String, date: Date)? {
        let candidates: [(String, Date?)] = [
            ("Opened", item.lastOpened),
            ("Downloaded", Self.downloaded.relevantDate(for: item, home: home)),
            // "Date added" alone is not activity: copying an old file into a folder resets it.
            // It still counts through Downloaded when the addition marks a download.
            ("Created", item.created), ("Edited", item.modified)
        ]
        var best: (label: String, date: Date)?
        for (label, value) in candidates {
            if let value, best.map({ value > $0.date }) ?? true { best = (label, value) }
        }
        return best
    }
}

/// ~/Downloads as a path, computed once per home: `relevantDate` runs for every item on every
/// refilter, and building the path each time was a fifth of the filtering time.
private enum DownloadsFolder {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: (home: URL, path: String)?

    static func path(home: URL) -> String {
        lock.lock(); defer { lock.unlock() }
        if let cached, cached.home == home { return cached.path }
        var path = home.standardizedFileURL.appendingPathComponent("Downloads").path
        path.makeContiguousUTF8()
        cached = (home, path)
        return path
    }
}
