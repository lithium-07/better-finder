import Foundation
import BetterFinderCore

struct BrowserTab: Identifiable {
    let id = UUID()
    var location: SidebarItem? = .recents(.activity)
    var text = ""
    var scope = SearchScope.current
    var back: [SidebarItem] = []
    var forward: [SidebarItem] = []
    var filters = FilterSettings()
    var title: String {
        if !text.isEmpty { return text }
        switch location {
        case .folder(let url): return url.lastPathComponent
        case .recents(let kind): return kind.title
        case nil: return "New Tab"
        }
    }

    /// What tells two tabs with the same title apart: the folder's parent, or the searched location.
    var context: String {
        switch location {
        case .folder(let url): return text.isEmpty ? url.deletingLastPathComponent().lastPathComponent : url.lastPathComponent
        case .recents(let kind): return text.isEmpty ? "" : kind.title
        case nil: return ""
        }
    }

    /// The full location, for tooltips.
    var detail: String {
        switch location {
        case .folder(let url): return text.isEmpty ? url.path : "“\(text)” in \(url.path)"
        case .recents(let kind): return text.isEmpty ? "Recents · \(kind.title)" : "“\(text)” in Recents · \(kind.title)"
        case nil: return "New Tab"
        }
    }
}

struct SavedSearch: Codable, Identifiable {
    var id = UUID()
    let text: String
    let path: String?
    let kind: RecentsKind?
    let everywhere: Bool
    let filters: FilterSettings

    /// Where it searches, for labels and tooltips.
    var context: String {
        if everywhere { return "Home" }
        if let path { return (path as NSString).lastPathComponent }
        return kind?.title ?? "Recents"
    }
    var detail: String {
        if everywhere { return "“\(text)” everywhere in Home" }
        if let path { return "“\(text)” in \(path)" }
        return "“\(text)” in Recents · \((kind ?? .activity).title)"
    }
    /// The folder it was saved in has since been moved or deleted.
    var folderMissing: Bool {
        guard let path, !everywhere else { return false }
        return !FileManager.default.fileExists(atPath: path)
    }
    static func read() -> [Self] {
        guard let data = UserDefaults.standard.data(forKey: "saved") else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }
}
