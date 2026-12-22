import SwiftUI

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
