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
        case .opened: "eye"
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
        case .downloaded: ["kMDItemDownloadedDate", "kMDItemDateAdded"]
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
            let downloads = home.appendingPathComponent("Downloads")
            if item.parentURL.standardizedFileURL.path == downloads.standardizedFileURL.path {
                return item.added ?? item.created
            }
            return nil
        case .activity:
            let dates = RecentsKind.allCases
                .filter { $0 != .activity }
                .compactMap { $0.relevantDate(for: item, home: home) }
            return dates.max()
        }
    }
}
