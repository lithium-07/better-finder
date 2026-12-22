import AppKit
import BetterFinderCore

extension AppModel {
    var downloadsURL: URL { home.appendingPathComponent("Downloads") }

    /// Folders macOS guards per app, plus favorites the user added.
    var accessLocations: [URL] {
        var urls = ["Downloads", "Documents", "Desktop"].map { home.appendingPathComponent($0) }
        urls += favorites.filter { !urls.contains($0) }
        return urls
    }

    func accessState(for url: URL) -> AccessState { access[url.standardizedFileURL] ?? .unknown }

    /// Guarded folders the user has explicitly not allowed. Their files are hidden everywhere.
    var deniedLocations: [URL] { accessLocations.filter { accessState(for: $0) == .denied } }

    /// Checks every location quietly. Where access was already granted nothing is shown; macOS only
    /// prompts for a folder it has never asked about, using the reasons in Info.plist.
    func refreshAccess(thenReload: Bool = false) {
        let locations = accessLocations
        Task.detached(priority: .userInitiated) {
            var checked: [URL: AccessState] = [:]
            for url in locations { checked[url.standardizedFileURL] = FolderAccess.check(url) }
            let states = checked
            let replaced = states.values.contains(.denied) && FolderAccess.replacedSinceLaunch()
            await MainActor.run {
                let changed = states != self.access
                self.access = states
                self.replacedSinceLaunch = replaced
                if changed || thenReload { self.reload(preservingRows: true) }
            }
        }
    }

    func addAccessLocation() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Allow"
        panel.message = "Choose folders BetterFinder may show. They are added to Favorites."
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach(addFavorite)
        refreshAccess()
    }
}
