import BetterFinderCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section("Recents") {
                ForEach(RecentsKind.allCases) { kind in
                    Label {
                        Text(kind.title)
                    } icon: {
                        Image(systemName: kind.symbol)
                            .font(.system(size: kind == .opened ? 13 : 14, weight: .regular))
                            .frame(width: 17, height: 17)
                    }
                    .tag(SidebarItem.recents(kind))
                }
            }

            if !model.pinned.isEmpty {
                Section("Pinned") {
                    let labels = model.pinLabels
                    ForEach(model.pinned, id: \.self) { url in
                        let missing = !FileManager.default.fileExists(atPath: url.path)
                        Button(labels[url] ?? url.lastPathComponent) { model.openPin(url) }
                            .buttonStyle(.plain)
                            .foregroundStyle(missing ? .secondary : .primary)
                            .help(missing ? "Missing: \(url.path)" : url.path)
                            .contextMenu {
                                Button("Unpin") { model.pinned.removeAll { $0 == url } }
                                Button("Reveal in Finder") { model.revealInFinder([url]) }
                            }
                    }
                }
            }
            if !model.saved.isEmpty {
                Section("Saved Searches") {
                    let labels = model.savedLabels
                    ForEach(model.saved) { search in
                        let missing = search.folderMissing
                        Button(labels[search.id] ?? search.text) { model.restore(search) }.buttonStyle(.plain)
                            .foregroundStyle(missing ? .secondary : .primary)
                            .help(missing ? "Folder missing: \(search.detail)" : search.detail)
                            .contextMenu { Button("Remove") { model.saved.removeAll { $0.id == search.id } } }
                    }
                }
            }
            Section("Locations") {
                ForEach(model.locations, id: \.self) { url in
                    folderRow(url, symbol: symbol(for: url))
                }
            }

            if !model.volumes.isEmpty {
                Section("Volumes") {
                    ForEach(model.volumes, id: \.self) { url in
                        Label(model.volumeName(url), systemImage: "externaldrive")
                            .tag(SidebarItem.folder(url))
                            .help(url.path)
                            .dropDestination(for: URL.self) { urls, _ in model.drop(urls, into: url) }
                    }
                }
            }

            Section {
                ForEach(model.favorites, id: \.self) { url in
                    folderRow(url, symbol: "folder")
                        .contextMenu {
                            Button("Remove from Favorites") { model.removeFavorite(url) }
                            Button("Reveal in Finder") { model.revealInFinder([url]) }
                        }
                }
                .onMove { model.favorites.move(fromOffsets: $0, toOffset: $1) }
            } header: {
                HStack {
                    Text("Favorites")
                    Spacer()
                    Button { model.addFavoriteFromPanel() } label: { Image(systemName: "plus") }
                        .buttonStyle(.borderless)
                        .help("Add a folder to Favorites")
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func folderRow(_ url: URL, symbol: String) -> some View {
        Label(model.displayName(for: url), systemImage: symbol)
            .tag(SidebarItem.folder(url))
            .help(url.abbreviatedPath(home: model.home))
            .dropDestination(for: URL.self) { urls, _ in
                model.drop(urls, into: url)
            }
    }

    private func symbol(for url: URL) -> String {
        if url == model.home { return "house" }
        switch url.lastPathComponent {
        case "Desktop": return "menubar.dock.rectangle"
        case "Documents": return "doc"
        case "Downloads": return "arrow.down.circle"
        case "com~apple~CloudDocs": return "icloud"
        case "Applications": return "square.grid.3x3"
        default: return "folder"
        }
    }
}
