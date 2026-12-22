import Foundation
import BetterFinderCore

extension AppModel {
    func saveSearch() {
        guard isSearching else { return }
        saved.append(SavedSearch(text: searchText, path: currentFolder?.path, kind: currentRecents,
                                 everywhere: searchScope == .everywhere, filters: filters))
    }

    func restore(_ search: SavedSearch) {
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
