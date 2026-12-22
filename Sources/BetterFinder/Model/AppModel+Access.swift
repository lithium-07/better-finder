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

    /// Checks every location. Before onboarding, checking would trigger the macOS prompts
    /// unannounced, so it waits until the user chooses to continue.
    func refreshAccess(thenReload: Bool = false) {
        guard accessOnboarded else { return }
        let locations = accessLocations
        Task.detached(priority: .userInitiated) {
            var states: [URL: AccessState] = [:]
            for url in locations { states[url.standardizedFileURL] = FolderAccess.check(url) }
            await MainActor.run {
                let changed = states != self.access
                self.access = states
                if changed || thenReload { self.reload(preservingRows: true) }
            }
        }
    }

    /// Called from the first-run sheet: requests each folder in turn (one macOS prompt each).
    func completeAccessOnboarding() {
        accessOnboarded = true
        UserDefaults.standard.set(true, forKey: "accessOnboarded")
        showAccessOnboarding = false
        refreshAccess(thenReload: true)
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
