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
}

struct SavedSearch: Codable, Identifiable {
    var id = UUID()
    let text: String
    let path: String?
    let kind: RecentsKind?
    let everywhere: Bool
    let filters: FilterSettings
    static func read() -> [Self] {
        guard let data = UserDefaults.standard.data(forKey: "saved") else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }
}
