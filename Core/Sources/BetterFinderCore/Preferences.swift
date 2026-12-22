import Foundation

/// A table sort that can be saved: which column, which direction.
public struct SortPreference: Codable, Equatable, Sendable {
    public enum Key: String, Codable, CaseIterable, Sendable {
        case name, date, activity, kind, location, size
    }

    public var key: Key
    public var ascending: Bool

    public init(key: Key, ascending: Bool) {
        self.key = key
        self.ascending = ascending
    }

    /// Recents read newest first; folders read like Finder, by name.
    public static let recentsDefault = SortPreference(key: .date, ascending: false)
    public static let folderDefault = SortPreference(key: .name, ascending: true)
}

public enum DisplayLabels {
    /// Titles, with their context added where two entries share a title ("src — app", "src — web").
    /// Entries that share both keep the same label: they show the same thing.
    public static func disambiguated(titles entries: [(title: String, context: String)]) -> [String] {
        var counts: [String: Int] = [:]
        for entry in entries { counts[entry.title, default: 0] += 1 }
        return entries.map { entry in
            (counts[entry.title] ?? 0) > 1 && !entry.context.isEmpty ? "\(entry.title) — \(entry.context)" : entry.title
        }
    }

    /// File names, with the enclosing folder added where two entries share a name.
    public static func disambiguated(_ urls: [URL]) -> [URL: String] {
        var counts: [String: Int] = [:]
        for url in urls { counts[url.lastPathComponent, default: 0] += 1 }
        var labels: [URL: String] = [:]
        for url in urls {
            let name = url.lastPathComponent
            labels[url] = (counts[name] ?? 0) > 1 ? "\(name) — \(url.deletingLastPathComponent().lastPathComponent)" : name
        }
        return labels
    }
}
