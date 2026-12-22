import BetterFinderCore
import SwiftUI
import UniformTypeIdentifiers

struct FileTableView: View {
    @Environment(AppModel.self) private var model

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
            } else if model.liveRecents && !model.updating && model.rows.count <= 1 {
                Text("Listening for Spotlight updates. More files may appear as macOS indexes them.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: model.selectedIDs) {
            // Keep an open Quick Look panel following the selection.
            if model.previewURL != nil { model.previewURL = model.selectedURLs.first }
        }
    }

    private var table: some View {
        @Bindable var model = model
        return Table(of: FileRow.self, selection: $model.selectedIDs, sortOrder: $model.sortOrder) {
            TableColumn("Name", value: \FileRow.name) { (row: FileRow) in NameCell(row: row) }
                .width(min: 200, ideal: 340)
            TableColumn(Text(model.dateColumnTitle), value: \FileRow.date) { (row: FileRow) in
                SecondaryCell(text: row.dateText)
            }
            .width(min: 110, ideal: 160)
            TableColumn("Activity", value: \FileRow.activity) { (row: FileRow) in
                SecondaryCell(text: row.activity)
            }.width(min: 72, ideal: 96)
            TableColumn("Kind", value: \FileRow.kind) { (row: FileRow) in SecondaryCell(text: row.kind) }
                .width(min: 60, ideal: 90)
            TableColumn("Where", value: \FileRow.location) { (row: FileRow) in
                SecondaryCell(text: row.location, truncation: .head)
            }
            .width(min: 100, ideal: 240)
            TableColumn("Size", value: \FileRow.size) { (row: FileRow) in
                SecondaryCell(text: row.sizeText)
            }
            .width(min: 55, ideal: 75)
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
        if let error = model.searchError {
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
            ContentUnavailableView("No files", systemImage: "tray",
                description: model.liveRecents ? Text("Listening for Spotlight updates. New results appear automatically.") : nil)
        }
    }
}

private struct NameCell: View {
    let row: FileRow

    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: IconCache.shared.icon(for: row.item))
                .resizable()
                .frame(width: 16, height: 16)
            Text(row.name)
                .lineLimit(1)
                .truncationMode(.middle)
            if let count = row.groupCount {
                Text("\(count.formatted()) files")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    .foregroundStyle(.secondary)
                    .help("A burst of activity in this folder, collapsed into one row")
            }
        }
        .help(row.item.path)
    }
}

private struct SecondaryCell: View {
    let text: String
    var truncation: Text.TruncationMode = .tail

    var body: some View {
        Text(text)
            .lineLimit(1)
            .truncationMode(truncation)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}

struct FileContextMenu: View {
    @Environment(AppModel.self) private var model
    let urls: [URL]

    var body: some View {
        if urls.contains(where: { model.isGroup($0) }) {
            if urls.count == 1 { Button("Open Group Folder") { model.open(urls) } }
            Button("Reveal in Finder") { model.revealInFinder(urls) }
        } else if !urls.isEmpty {
            if urls.count == 1, let url = urls.first {
                if model.pinned.contains(url) {
                    Button("Unpin") { model.pinned.removeAll { $0 == url } }
                } else {
                    Button("Pin to Sidebar") { model.pinned.append(url) }
                }
            }
            Button("Open") { model.open(urls) }
            Button("Quick Look") {
                model.selectedIDs = Set(urls)
                model.previewURL = urls.first
            }
            if urls.count == 1, let url = urls.first {
                Button("Show in Enclosing Folder") { model.showInEnclosingFolder(url) }
            }
            Button("Reveal in Finder") { model.revealInFinder(urls) }
            Divider()
            if urls.count == 1, let url = urls.first {
                Button("Rename…") { model.beginRename(url) }
            }
            Button("Duplicate") { model.duplicate(urls) }
            Button("Move To…") { model.chooseFolderAndTransfer(urls, copy: false) }
            Button("Copy To…") { model.chooseFolderAndTransfer(urls, copy: true) }
            Button("Move to Trash") { model.trash(urls) }
            Divider()
            Button("Copy") { model.copyFilesToPasteboard(urls) }
            Button("Copy Path") { model.copyPaths(urls) }
            Divider()
            if urls.count == 1, let url = urls.first {
                if model.item(for: url)?.isBrowsableFolder == true {
                    Button("Add to Favorites") { model.addFavorite(url) }
                    Button("Hide This Folder from Results") { model.exclude(url) }
                } else {
                    let parent = url.deletingLastPathComponent()
                    Button("Hide Everything in “\(parent.lastPathComponent)”") { model.exclude(parent) }
                }
            }
        }
    }
}
