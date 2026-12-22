import Foundation
import BetterFinderCore

extension AppModel {
    func saveSearch() {
        guard isSearching else { return }
        saved.append(SavedSearch(text: searchText, path: currentFolder?.path, kind: currentRecents,
                                 everywhere: searchScope == .everywhere, filters: filters))
    }

    /// Tab titles, with context added where two tabs would otherwise look the same.
    var tabLabels: [String] {
        let current = BrowserTab(location: selection, text: searchText, scope: searchScope, filters: filters)
        let shown = tabs.indices.map { $0 == activeTab ? current : tabs[$0] }
        return DisplayLabels.disambiguated(titles: shown.map { ($0.title, $0.context) })
    }

    func tabDetail(_ index: Int) -> String {
        index == activeTab
            ? BrowserTab(location: selection, text: searchText, scope: searchScope, filters: filters).detail
            : tabs[index].detail
    }

    var savedLabels: [UUID: String] {
        let labels = DisplayLabels.disambiguated(titles: saved.map { ($0.text, $0.context) })
        return Dictionary(uniqueKeysWithValues: zip(saved.map(\.id), labels))
    }

    func restore(_ search: SavedSearch) {
        if search.folderMissing, let path = search.path {
            alertMessage = "The folder this search was saved in, “\((path as NSString).lastPathComponent)”, is no longer at \((path as NSString).deletingLastPathComponent). Remove the saved search, or save it again from the folder’s new location."
            return
        }
        var tab = BrowserTab()
        tab.location = search.path.map { SidebarItem.folder(URL(fileURLWithPath: $0, isDirectory: true)) }
            ?? .recents(search.kind ?? .activity)
        tab.text = search.text
        tab.scope = search.everywhere ? .everywhere : .current
        tab.filters = search.filters
        apply(tab)
    }

    func switchTab(_ index: Int) {
        guard tabs.indices.contains(index), index != activeTab else { return }
        tabs[activeTab] = BrowserTab(location: selection, text: searchText, scope: searchScope,
                                     back: backStack, forward: forwardStack, filters: filters)
        activeTab = index
        apply(tabs[index])
    }

    func newTab() {
        var tab = BrowserTab()
        tab.filters = filters
        tabs.append(tab)
        switchTab(tabs.count - 1)
    }

    func closeTab() {
        guard tabs.count > 1 else { return }
        tabs.remove(at: activeTab)
        activeTab = min(activeTab, tabs.count - 1)
        apply(tabs[activeTab])
    }

    private func apply(_ tab: BrowserTab) {
        renameTarget = nil
        restoring = true
        selection = tab.location
        searchText = tab.text
        searchScope = tab.scope
        backStack = tab.back
        forwardStack = tab.forward
        var settings = tab.filters
        settings.excludedPaths = filters.excludedPaths
        filters = settings
        showEverything = false
        restoring = false
        reload()
    }
}
