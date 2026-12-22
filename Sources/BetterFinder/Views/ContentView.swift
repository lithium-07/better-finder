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
                ViewNotices()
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
        .confirmationDialog(model.confirmation?.title ?? "", isPresented: Binding(
            get: { model.confirmation != nil },
            set: { if !$0 { model.confirmation = nil } }
        ), presenting: model.confirmation) { pending in
            Button(pending.actionTitle, role: .destructive) { pending.action() }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text(pending.message)
        }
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

/// Slim banners above the table: background updates and locations hidden for lack of access.
struct ViewNotices: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.updating && !model.rows.isEmpty {
            notice {
                ProgressView().controlSize(.small)
                Text(model.showingCachedRows ? "Showing results from your last visit · updating…" : model.loadingMessage)
                    .foregroundStyle(.secondary)
            }
        }
        if let note = model.directSearchNote, model.isSearching {
            notice {
                Image(systemName: "externaldrive").foregroundStyle(.secondary).accessibilityHidden(true)
                Text(note).foregroundStyle(.secondary)
            }
        }
        if model.currentFolder == nil, !model.deniedLocations.isEmpty, model.replacedSinceLaunch {
            notice {
                Image(systemName: "arrow.clockwise.circle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("BetterFinder was updated while open, so macOS is blocking its access to \(model.deniedLocations.map { model.displayName(for: $0) }.formatted()). Relaunch to restore it.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Relaunch") { FolderAccess.relaunch() }
            }
        } else if model.currentFolder == nil, !model.deniedLocations.isEmpty, FolderAccess.startedFromShell {
            notice {
                Image(systemName: "terminal").foregroundStyle(.orange).accessibilityHidden(true)
                Text("BetterFinder was started from Terminal, so macOS applies Terminal’s folder permissions and hides \(model.deniedLocations.map { model.displayName(for: $0) }.formatted()). Open BetterFinder from Finder or with `make run-app` instead.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Relaunch") { FolderAccess.relaunch() }
            }
        } else if model.currentFolder == nil, !model.deniedLocations.isEmpty {
            notice {
                Image(systemName: "lock.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Files in \(model.deniedLocations.map { model.displayName(for: $0) }.formatted()) are hidden: BetterFinder isn’t allowed to read them.")
                    .foregroundStyle(.secondary)
                    .help("Allow BetterFinder under Privacy & Security › Files and Folders. If it already shows as allowed, turn it off and on again.")
                Spacer()
                Button("Open System Settings") { FolderAccess.openPrivacySettings() }
                Button("Check Again") { model.refreshAccess(thenReload: true) }
            }
        }
    }

    private func notice<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) { content(); Spacer(minLength: 0) }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            Divider()
        }
    }
}
