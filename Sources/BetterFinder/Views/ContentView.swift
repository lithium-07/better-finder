import QuickLook
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 320)
        } detail: {
            VStack(spacing: 0) {
                WorkspaceBar()
                FilterBar()
                Divider()
                if model.updating && !model.rows.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(model.loadingMessage).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    Divider()
                }
                FileTableView()
                Divider()
                StatusBar()
            }
            .navigationTitle(model.title)
            .navigationSubtitle(model.subtitle)
            .toolbar { NavigationToolbar() }
            .searchable(text: $model.searchText, placement: .toolbar, prompt: "Search  ·  kind:pdf  in:downloads  -draft")
            .searchScopes($model.searchScope) {
                Text(model.currentFolder == nil ? "Recents" : "This Folder").tag(SearchScope.current)
                Text("Entire Home").tag(SearchScope.everywhere)
            }
        }
        .inspector(isPresented: $model.inspectorVisible) { FileInspector().inspectorColumnWidth(min: 250, ideal: 310, max: 450) }
        .quickLookPreview($model.previewURL, in: model.selectedURLs)
        .alert("Rename", isPresented: Binding(
            get: { model.renameTarget != nil },
            set: { if !$0 { model.renameTarget = nil } }
        )) {
            TextField("Name", text: $model.renameText)
            Button("Rename") { model.commitRename() }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { model.renameTarget = nil }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}

struct NavigationToolbar: ToolbarContent {
    @Environment(AppModel.self) private var model

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { model.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                .disabled(model.backStack.isEmpty)
                .help("Back (⌘[)")
            Button { model.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                .disabled(model.forwardStack.isEmpty)
                .help("Forward (⌘])")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.goToEnclosingFolder() } label: { Label("Enclosing Folder", systemImage: "arrow.turn.left.up") }
                .disabled(model.currentFolder == nil)
                .help("Enclosing Folder (⌘↑)")
            if model.isSearching {
                Button { model.saveSearch() } label: { Label("Save Search", systemImage: "bookmark") }
            }
            Button { model.newTab() } label: { Label("New Tab", systemImage: "plus") }
            Button { model.inspectorVisible.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }
            Button { model.newFolder() } label: { Label("New Folder", systemImage: "folder.badge.plus") }
                .disabled(model.currentFolder == nil)
                .help("New Folder (⇧⌘N)")
        }
    }
}

struct StatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            if model.isLoading {
                Text("Loading…").foregroundStyle(.secondary)
            }
            if model.transferring { ProgressView().controlSize(.small) }
            if model.liveRecents && !model.updating {
                Label("Live", systemImage: "bolt.horizontal.circle")
                    .help("Listening for Spotlight updates. New results appear automatically.")
            }
            if !model.updating, let date = model.lastRefresh {
                Text("Updated " + date.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
            }
            if let error = model.hotkeyError { Text(error) }
            if !model.isLoading { Text(summary).foregroundStyle(.secondary) }
            Spacer()
            if model.showEverything {
                Button("Showing everything · Restore filters") { model.showEverything = false }
                    .buttonStyle(.link)
            } else if model.hiddenCount > 0 {
                Button("\(model.hiddenCount.formatted()) hidden by filters · Show") { model.showEverything = true }
                    .buttonStyle(.link)
                    .help("Temporarily show files hidden by your noise filters")
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private var summary: String {
        let count = model.rows.count
        var text = "\(count.formatted()) item\(count == 1 ? "" : "s")"
        if model.truncated { text += " (first \(AppModel.rowLimit.formatted()) shown)" }
        if !model.selectedIDs.isEmpty { text = "\(model.selectedIDs.count) of " + text + " selected" }
        return text
    }
}
