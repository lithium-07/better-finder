import Foundation
import BetterFinderCore

/// One table row: a file plus precomputed, sortable display values.
struct FileRow: Identifiable, Hashable, Sendable {
    let item: FileItem
    let date: Date
    let activity: String
    let dateText: String
    let kind: String
    let location: String
    let size: Int64
    let sizeText: String
    /// Set when this row stands for a collapsed burst of files in a folder.
    let groupCount: Int?

    var id: URL { item.url }
    var name: String { item.name }

    init(item: FileItem, date: Date?, home: URL, groupCount: Int? = nil, kindFilter: RecentsKind? = nil) {
        self.activity = groupCount != nil ? "Grouped" : (kindFilter == .activity
            ? RecentsKind.activity.latestEvent(for: item, home: home)?.label ?? "—"
            : kindFilter?.title ?? "Modified")
        self.item = item
        self.date = date ?? .distantPast
        self.dateText = FileRow.format(date)
        self.groupCount = groupCount
        self.kind = groupCount.map { "\($0.formatted()) files" } ?? item.category.kindLabel
        self.location = item.parentURL.abbreviatedPath(home: home)
        self.size = item.isBrowsableFolder ? -1 : (item.size ?? 0)
        self.sizeText = item.isBrowsableFolder || item.size == nil
            ? "—" : ByteCountFormatter.string(fromByteCount: item.size ?? 0, countStyle: .file)
    }

    static func format(_ date: Date?) -> String {
        guard let date else { return "—" }
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return "Today, \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday, \(time)" }
        if let days = calendar.dateComponents([.day], from: date, to: Date()).day, days < 6, days >= 0 {
            return date.formatted(.dateTime.weekday(.wide)) + ", " + time
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}
