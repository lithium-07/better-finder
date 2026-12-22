import SwiftUI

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
