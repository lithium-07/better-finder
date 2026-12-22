import AppKit
import BetterFinderCore

extension AppModel {
    func addFavorite(_ url: URL) {
        let url = url.standardizedFileURL
        if !favorites.contains(url) { favorites.append(url) }
    }

    func addFavoriteFromPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Add to Favorites"
        if panel.runModal() == .OK { panel.urls.forEach(addFavorite) }
    }

    func removeFavorite(_ url: URL) {
        favorites.removeAll { $0 == url }
    }

    func exclude(_ folder: URL) {
        let path = folder.standardizedFileURL.path
        if !filters.excludedPaths.contains(path) { filters.excludedPaths.append(path) }
    }
}
