import AppKit
import BetterFinderCore

extension AppModel {
    // MARK: Navigation actions

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        if let current = selection { forwardStack.append(current) }
        navigatingHistory = true
        selection = previous
        navigatingHistory = false
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let current = selection { backStack.append(current) }
        navigatingHistory = true
        selection = next
        navigatingHistory = false
    }

    func goToEnclosingFolder() {
        guard let folder = currentFolder, folder.path != "/" else { return }
        pendingSelection = folder
        selection = .folder(folder.deletingLastPathComponent())
    }

    func showInEnclosingFolder(_ url: URL) {
        pendingSelection = url.standardizedFileURL
        let parent = url.deletingLastPathComponent().standardizedFileURL
        if selection == .folder(parent) { reload() } else { selection = .folder(parent) }
    }

    func toggleCategory(_ category: FileCategory) {
        if filters.categories.contains(category) {
            filters.categories.remove(category)
        } else {
            filters.categories.insert(category)
        }
    }

    func item(for url: URL) -> FileItem? {
        rows.first { $0.id == url }?.item
    }
}
