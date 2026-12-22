import BetterFinderCore
import SwiftUI
import UniformTypeIdentifiers

struct FileTableView: View {
    @Environment(AppModel.self) private var model
    /// Column widths, order and visibility (right-click a column header), kept per window.
    @SceneStorage("BetterFinder.columns") private var columns = TableColumnCustomization<FileRow>()

    var body: some View {
        table
        .contextMenu(forSelectionType: URL.self) { urls in
            FileContextMenu(urls: model.ordered(urls))
        } primaryAction: { urls in
            model.open(model.ordered(urls))
        }
        .onKeyPress(.space) {
            model.toggleQuickLook()
            return .handled
        }
        .onKeyPress(.return) {
            guard model.selectedIDs.count == 1 else { return .ignored }
            model.beginRename()
            return .handled
        }
        .onKeyPress(keys: [.delete]) { press in
            guard press.modifiers.contains(.command) else { return .ignored }
            model.trashSelection()
            return .handled
        }
        .onKeyPress(keys: [.downArrow]) { press in
            guard press.modifiers.contains(.command) else { return .ignored }
            model.openSelection()
            return .handled
        }
        .onCopyCommand {
            model.canAct(model.selectedURLs) ? model.selectedURLs.map { NSItemProvider(object: $0 as NSURL) } : []
        }
        .onPasteCommand(of: [.fileURL]) { providers in
            model.paste(providers)
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let folder = model.currentFolder else { return false }
            return model.drop(urls, into: folder)
        }
        .overlay {
            if model.rows.isEmpty {
                if model.updating {
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.regular)
                        Text(model.loadingMessage).font(.headline)
                        if model.currentRecents != nil && model.lastRefresh == nil {
                            Text("Recent files will appear here as soon as the search finishes.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding()
                    .accessibilityElement(children: .combine)
                } else {
                    emptyState
                }
            }
        }
        .onChange(of: model.selectedIDs) {
            // Keep an open Quick Look panel following the selection.
            if model.previewURL != nil { model.previewURL = model.selectedURLs.first }
        }
    }

    private var table: some View {
        @Bindable var model = model
        return Table(of: FileRow.self, selection: $model.selectedIDs, sortOrder: $model.sortOrder,
                     columnCustomization: $columns) {
            TableColumn("Name", value: \FileRow.name) { (row: FileRow) in NameCell(row: row) }
                .width(min: 200, ideal: 340)
            .customizationID("name")
            .disabledCustomizationBehavior(.visibility)
            TableColumn(Text(model.dateColumnTitle), value: \FileRow.date) { (row: FileRow) in
                SecondaryCell(text: row.dateText)
            }
            .width(min: 110, ideal: 160)
            .customizationID("date")
            TableColumn("Activity", value: \FileRow.activity) { (row: FileRow) in
                SecondaryCell(text: row.activity)
            }.width(min: 72, ideal: 96)
            .customizationID("activity")
            TableColumn("Kind", value: \FileRow.kind) { (row: FileRow) in SecondaryCell(text: row.kind) }
                .width(min: 60, ideal: 90)
            .customizationID("kind")
            TableColumn("Where", value: \FileRow.location) { (row: FileRow) in
                SecondaryCell(text: row.location, truncation: .head)
            }
            .width(min: 100, ideal: 240)
            .customizationID("location")
            TableColumn("Size", value: \FileRow.size) { (row: FileRow) in
                SecondaryCell(text: row.sizeText)
            }
            .width(min: 55, ideal: 75)
            .customizationID("size")
        } rows: {
            ForEach(model.rows) { (row: FileRow) in
                if row.groupCount == nil {
                    TableRow(row).draggable(row.item.url)
                } else {
                    TableRow(row)
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.folderAccessDenied, model.replacedSinceLaunch {
            ContentUnavailableView {
                Label("Relaunch BetterFinder", systemImage: "arrow.clockwise.circle")
            } description: {
                Text("BetterFinder was updated while open, so macOS is blocking its access to this folder until it relaunches.")
            } actions: {
                Button("Relaunch") { FolderAccess.relaunch() }
            }
        } else if model.folderAccessDenied, FolderAccess.startedFromShell {
            ContentUnavailableView {
                Label("Started from Terminal", systemImage: "terminal")
            } description: {
                Text("macOS applies Terminal’s folder permissions to BetterFinder when Terminal starts it. Relaunch it the usual way to use its own.")
            } actions: {
                Button("Relaunch") { FolderAccess.relaunch() }
            }
        } else if model.folderAccessDenied, let error = model.folderError {
            ContentUnavailableView {
                Label("No access", systemImage: "lock.fill")
            } description: {
                Text(error + " Allow it in System Settings › Privacy & Security › Files and Folders.")
            } actions: {
                Button("Open System Settings") { FolderAccess.openPrivacySettings() }
                Button("Try Again") { model.refreshAccess(thenReload: true) }
            }
        } else if let error = model.folderError {
            ContentUnavailableView {
                Label("Couldn’t read folder", systemImage: "exclamationmark.triangle")
            } description: { Text(error) } actions: { Button("Try Again") { model.reload() } }
        } else if let error = model.searchError {
            ContentUnavailableView {
                Label("Search unavailable", systemImage: "exclamationmark.triangle")
            } description: { Text(error) } actions: { Button("Retry") { model.reload() } }
        } else if model.hiddenCount > 0 && !model.showEverything {
            ContentUnavailableView {
                Label("Nothing to show", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("\(model.hiddenCount.formatted()) items are hidden by your filters.")
            } actions: {
                Button("Show Them") { model.showEverything = true }
            }
        } else if model.isSearching {
            ContentUnavailableView.search(text: model.searchText)
        } else {
            ContentUnavailableView {
                Label(model.currentRecents != nil ? "No recent files" : "Empty folder", systemImage: "tray")
            } description: {
                if model.currentRecents != nil {
                    Text("Nothing matched \(model.filters.timeRange.title.lowercased()). Try a longer time range.")
                }
            }
        }
    }
}
