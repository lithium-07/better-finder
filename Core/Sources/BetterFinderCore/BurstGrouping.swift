import Foundation

/// A row in a recents list: a single file, or a folder standing in for a burst of activity.
public struct GroupedEntry: Sendable {
    public let item: FileItem
    public let date: Date
    /// Number of files collapsed into this row; nil for a single file.
    public let groupCount: Int?
}

/// Collapses bursts of machine-generated activity (exports, caches, build output, app data)
/// so one busy folder shows as one row instead of flooding Recents with thousands of files.
public enum BurstGrouping {
    /// Any folder with at least `threshold` rows anywhere beneath it is replaced by a single row,
    /// deepest folders first, repeating upward so nested bursts fold into their common parent.
    /// Counting the whole subtree catches activity spread thinly across many small folders
    /// (typical of app data). Home and its direct children (Desktop, Documents, Downloads…)
    /// are never collapsed.
    public static func collapse(_ entries: [(FileItem, Date)], home: URL, threshold: Int) -> [GroupedEntry] {
        var nodes = entries.map { GroupedEntry(item: $0.0, date: $0.1, groupCount: nil) }
        // Components exclude the root: home "/Users/me" has 2; its children (never collapsed) have 3.
        let minimumDepth = PathString.depth(home.standardizedFileURL.path) + 2

        while true {
            // Rows beneath each collapsible folder.
            var counts: [[Substring]: Int] = [:]
            for node in nodes {
                let parent = node.item.parentPath.split(separator: "/")
                guard parent.count >= minimumDepth else { continue }
                for depth in minimumDepth...parent.count {
                    counts[Array(parent.prefix(depth)), default: 0] += 1
                }
            }
            let busy = Set(counts.compactMap { $0.value >= threshold ? $0.key : nil })
            // Collapse only the deepest busy folders this round: those with no busy folder beneath them.
            var hasBusyChild = Set<[Substring]>()
            for folder in busy where folder.count > minimumDepth {
                hasBusyChild.insert(Array(folder.dropLast()))
            }
            let targets = busy.subtracting(hasBusyChild)
            if targets.isEmpty { break }

            var kept: [GroupedEntry] = []
            var groups: [[Substring]: (count: Int, date: Date)] = [:]
            for node in nodes {
                let parent = node.item.parentPath.split(separator: "/")
                let target = parent.count >= minimumDepth
                    ? (minimumDepth...parent.count).lazy.map { Array(parent.prefix($0)) }.first(where: targets.contains)
                    : nil
                guard let target else {
                    kept.append(node)
                    continue
                }
                let previous = groups[target]
                groups[target] = (
                    (previous?.count ?? 0) + (node.groupCount ?? 1),
                    max(previous?.date ?? .distantPast, node.date)
                )
            }
            for (components, group) in groups {
                let path = "/" + components.joined(separator: "/")
                let folder = FileItem(
                    url: URL(fileURLWithPath: path, isDirectory: true),
                    isDirectory: true, isPackage: false, size: nil,
                    created: nil, modified: group.date, lastOpened: nil, added: nil, downloaded: nil, whereFrom: nil
                )
                kept.append(GroupedEntry(item: folder, date: group.date, groupCount: group.count))
            }
            nodes = kept
        }
        return nodes
    }
}
