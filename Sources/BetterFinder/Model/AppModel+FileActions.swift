import AppKit
import BetterFinderCore

extension AppModel {
    // MARK: File actions

    func open(_ urls: [URL]) {
        if urls.count == 1, let url = urls.first, isBrowsableFolder(url) {
            selection = .folder(url.standardizedFileURL)
            return
        }
        for url in urls { NSWorkspace.shared.open(url) }
    }

    func openSelection() { open(selectedURLs) }

    func isBrowsableFolder(_ url: URL) -> Bool {
        if let item = item(for: url) { return item.isBrowsableFolder }
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    func revealInFinder(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func toggleQuickLook() {
        if previewURL != nil {
            previewURL = nil
        } else {
            previewURL = selectedURLs.first
        }
    }

    func copyPaths(_ urls: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
    }

    func copyFilesToPasteboard(_ urls: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls as [NSURL])
    }

    func beginRename(_ url: URL? = nil) {
        guard let target = url ?? (selectedURLs.count == 1 ? selectedURLs.first : nil) else { return }
        guard canAct([target]) else { return }
        renameTarget = target
        renameText = target.lastPathComponent
    }

    func commitRename() {
        guard let target = renameTarget else { return }
        renameTarget = nil
        guard !isGroup(target), !transferring else { return }
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, newName != target.lastPathComponent else { return }
        guard !newName.contains("/") else {
            alertMessage = "Names can’t contain “/”."
            return
        }
        let destination = target.deletingLastPathComponent().appendingPathComponent(newName)
        perform("rename") {
            try FileManager.default.moveItem(at: target, to: destination)
            self.pendingSelection = destination.standardizedFileURL
        }
    }

    func trash(_ urls: [URL]) {
        guard canAct(urls) else { return }
        background("move to Trash") {
            for url in urls { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        }
    }

    func trashSelection() { trash(selectedURLs) }

    func duplicate(_ urls: [URL]) {
        guard canAct(urls) else { return }
        background("duplicate") {
            for url in urls {
                let copy = FileNaming.unique(url.lastPathComponent, in: url.deletingLastPathComponent(), suffix: " copy")
                try FileManager.default.copyItem(at: url, to: copy)
            }
        }
    }

    func newFolder() {
        guard !transferring, let folder = currentFolder else { return }
        let url = FileNaming.unique("untitled folder", in: folder)
        perform("create a folder") {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            self.pendingSelection = url.standardizedFileURL
            // The new directory is not in the asynchronous folder snapshot yet.
            self.renameTarget = url
            self.renameText = url.lastPathComponent
        }
    }

    /// Moves (or copies) items into `folder`, never overwriting: clashes get " 2", " 3"…
    func transfer(_ urls: [URL], to folder: URL, copy: Bool) {
        guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && !isGroup($0) }) else { return }
        let items = urls.filter { $0.deletingLastPathComponent().standardizedFileURL != folder.standardizedFileURL || copy }
        guard !items.isEmpty else { return }
        background(copy ? "copy" : "move") {
            for url in items {
                if folder.isInside(url) { throw CocoaError(.fileWriteInvalidFileName) }
                let destination = FileNaming.unique(url.lastPathComponent, in: folder)
                if copy {
                    try FileManager.default.copyItem(at: url, to: destination)
                } else {
                    try FileManager.default.moveItem(at: url, to: destination)
                }
            }
        }
    }

    /// Drag-and-drop: hold Option to copy instead of move.
    @discardableResult
    func drop(_ urls: [URL], into folder: URL) -> Bool {
        guard !transferring, !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && !isGroup($0) }) else { return false }
        transfer(urls, to: folder, copy: NSEvent.modifierFlags.contains(.option))
        return true
    }

    func chooseFolderAndTransfer(_ urls: [URL], copy: Bool) {
        guard canAct(urls) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = copy ? "Copy Here" : "Move Here"
        panel.message = "\(copy ? "Copy" : "Move") \(urls.count) item\(urls.count == 1 ? "" : "s") to…"
        if panel.runModal() == .OK, let folder = panel.url {
            transfer(urls, to: folder, copy: copy)
        }
    }

    func paste(_ providers: [NSItemProvider]) {
        guard let folder = currentFolder else { return }
        let urls = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        transfer(urls, to: folder, copy: true)
    }


    func isGroup(_ url: URL) -> Bool {
        rows.contains { $0.id == url && $0.groupCount != nil }
    }

    func canAct(_ urls: [URL]) -> Bool {
        !transferring && ResultPolicy.permitsActions(urls, visible: Set(rows.map(\.id)),
            groups: Set(rows.compactMap { $0.groupCount == nil ? nil : $0.id }))
    }

    func background(_ action: String, _ work: @escaping @Sendable () throws -> Void) {
        guard !transferring else { return }
        transferring = true
        Task {
            defer { transferring = false }
            do { try await Task.detached(priority: .userInitiated, operation: work).value }
            catch { alertMessage = "Couldn’t \(action): \(error.localizedDescription). Some items may already have completed." }
            reload(preservingRows: true)
        }
    }

    func perform(_ action: String, _ body: () throws -> Void) {
        do {
            try body()
        } catch {
            alertMessage = "Couldn’t \(action): \(error.localizedDescription)"
        }
        // Spotlight-backed views update on their own; folder views have a watcher, but be prompt.
        if currentFolder != nil && !sourceIsSpotlightSearch, let folder = currentFolder {
            loadFolder(folder, gen: generation)
        }
    }
}
