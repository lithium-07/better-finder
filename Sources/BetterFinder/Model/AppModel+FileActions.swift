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
        let report = FileOperationEngine().rename(target, to: newName)
        finish(report, kind: .rename, undoManager: currentUndoManager)
        if let destination = report.done.first?.destination { pendingSelection = destination.standardizedFileURL }
    }

    /// Trashing more than this many items asks first.
    static let confirmTrashAbove = 10

    func trash(_ urls: [URL]) {
        guard canAct(urls) else { return }
        if urls.count > Self.confirmTrashAbove {
            confirmation = PendingConfirmation(
                title: "Move \(urls.count) items to the Trash?",
                message: "You can put them back with Edit › Undo or from the Trash.",
                actionTitle: "Move to Trash") { [weak self] in self?.runOperation(.trash, urls, to: nil) }
            return
        }
        runOperation(.trash, urls, to: nil)
    }

    func trashSelection() { trash(selectedURLs) }

    func duplicate(_ urls: [URL]) {
        guard canAct(urls) else { return }
        runOperation(.duplicate, urls, to: nil)
    }

    func newFolder() {
        guard !transferring, let folder = currentFolder else { return }
        let report = FileOperationEngine().run(.newFolder, [folder], to: nil)
        finish(report, kind: .newFolder, undoManager: currentUndoManager)
        if let url = report.done.first?.destination {
            pendingSelection = url.standardizedFileURL
            // The new directory is not in the asynchronous folder snapshot yet.
            renameTarget = url
            renameText = url.lastPathComponent
        }
    }

    /// Moves (or copies) items into `folder`, never overwriting: clashes get " 2", " 3"…
    func transfer(_ urls: [URL], to folder: URL, copy: Bool) {
        guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && !isGroup($0) }) else { return }
        let items = urls.filter { $0.deletingLastPathComponent().standardizedFileURL != folder.standardizedFileURL || copy }
        guard !items.isEmpty else { return }
        runOperation(copy ? .copy : .move, items, to: folder)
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

    // MARK: Running operations

    var currentUndoManager: UndoManager? {
        NSApp.keyWindow?.undoManager ?? NSApp.mainWindow?.undoManager
    }

    /// Checks, runs in the background with progress and cancellation, then reports and registers undo.
    func runOperation(_ kind: FileOperationKind, _ urls: [URL], to destination: URL?) {
        guard !transferring, !urls.isEmpty else { return }
        let engine = FileOperationEngine()
        // Revalidate: the selection may be stale (files moved or deleted since the list loaded).
        if let issue = engine.preflight(kind, urls, to: destination) {
            alertMessage = issue.message
            if case .sourcesMissing = issue { reload(preservingRows: true) }
            return
        }
        let progress = OperationProgress(kind: kind, total: urls.count)
        operation = progress
        let token = progress.token
        let undoManager = currentUndoManager
        Task {
            let report = await Task.detached(priority: .userInitiated) {
                engine.run(kind, urls, to: destination, cancel: token) { completed, total, current in
                    Task { @MainActor in
                        self.operation?.completed = completed
                        self.operation?.total = total
                        self.operation?.current = current
                    }
                }
            }.value
            operation = nil
            finish(report, kind: kind, undoManager: undoManager)
        }
    }

    func cancelOperation() {
        operation?.token.cancel()
    }

    /// Reports failures and cancellations, registers undo, and refreshes the view.
    func finish(_ report: OperationReport, kind: FileOperationKind, undoManager: UndoManager?) {
        if let record = report.undo, let undoManager {
            undoManager.registerUndo(withTarget: self) { model in
                MainActor.assumeIsolated { model.undo(record) }
            }
            undoManager.setActionName(kind.verb)
        }
        let failed = report.failed
        if !failed.isEmpty {
            let names = failed.prefix(3).map { "“\($0.source.lastPathComponent)”" }.formatted()
            let more = failed.count > 3 ? " and \(failed.count - 3) more" : ""
            let reason: String
            if case .failed(let message) = failed[0].outcome { reason = message } else { reason = "" }
            alertMessage = "\(kind.verb): \(report.done.count) succeeded, \(failed.count) failed (\(names)\(more)). \(reason)"
        } else if report.cancelled {
            alertMessage = "\(kind.verb) cancelled after \(report.done.count) of \(report.results.count) items. "
                + "Completed items stay where they are; nothing was left half-copied."
        }
        refreshAfterChange()
    }

    func undo(_ record: UndoRecord) {
        let report = FileOperationEngine().undo(record)
        let failed = report.failed
        if !failed.isEmpty {
            alertMessage = "\(record.title): \(failed.count) item\(failed.count == 1 ? "" : "s") couldn’t be restored "
                + "because something else is now at the original location or the item is gone."
        }
        refreshAfterChange()
    }

    func refreshAfterChange() {
        // Spotlight-backed views update on their own; folder views have a watcher, but be prompt.
        if let folder = currentFolder, !sourceIsSpotlightSearch {
            loadFolder(folder, gen: generation)
        } else {
            reload(preservingRows: true)
        }
    }

    func isGroup(_ url: URL) -> Bool {
        rows.contains { $0.id == url && $0.groupCount != nil }
    }

    func canAct(_ urls: [URL]) -> Bool {
        !transferring && ResultPolicy.permitsActions(urls, visible: Set(rows.map(\.id)),
            groups: Set(rows.compactMap { $0.groupCount == nil ? nil : $0.id }))
    }
}
