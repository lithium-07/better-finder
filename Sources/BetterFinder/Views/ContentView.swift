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
