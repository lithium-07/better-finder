import AppKit
import BetterFinderCore
import SwiftUI

struct FilterSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Hide noise") {
                Toggle("Code files", isOn: $model.filters.hideCode)
                Toggle("Hidden & internal files", isOn: $model.filters.hideInternal)
                Toggle("Developer folders (node_modules, build, .git…)", isOn: $model.filters.hideDeveloperFolders)
                Toggle("Everything inside code repositories", isOn: $model.filters.hideInsideRepositories)
                Toggle("~/Library (keeps iCloud Drive)", isOn: $model.filters.hideLibrary)
                Toggle("Collapse busy folders in Recents", isOn: $model.filters.collapseBursts)
                    .help("A folder with 20+ recent files (exports, caches, app data) shows as one row")
            }

            Section {
                if model.filters.excludedPaths.isEmpty {
                    Text("No excluded folders. Right-click a file or folder and choose “Hide…” to add one.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.filters.excludedPaths, id: \.self) { path in
                    HStack {
                        Image(systemName: "folder")
                        Text(URL(fileURLWithPath: path).abbreviatedPath(home: model.home))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button(role: .destructive) {
                            model.filters.excludedPaths.removeAll { $0 == path }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Button("Add Folder…") {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = false
                    panel.canChooseDirectories = true
                    panel.allowsMultipleSelection = true
                    if panel.runModal() == .OK { panel.urls.forEach(model.exclude) }
                }
            } header: {
                Text("Excluded folders")
            } footer: {
                Text("Files inside these folders never appear in Recents or search results.")
                    .foregroundStyle(.secondary)
            }
            CacheSettingsSection()
        }
        .formStyle(.grouped)
    }
}

struct CacheSettingsSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Section {
            let _ = model.cacheClears  // re-read the size after clearing
            LabeledContent("Saved Recents", value: ByteCountFormatter.string(fromByteCount: CacheStore.size, countStyle: .file))
            Button("Clear Saved Results") { model.clearCache() }
        } header: {
            Text("Cache")
        } footer: {
            Text("BetterFinder keeps the last rows of each Recents view on this Mac so windows open instantly. "
                + "They are replaced by live results within seconds and never leave your Mac.")
                .foregroundStyle(.secondary)
        }
    }
}

struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let _ = model.hotKeyRevision
        Form {
            Picker("Open new windows in", selection: Binding(
                get: { model.startLocation }, set: { model.startLocation = $0; model.hotKeyRevision += 1 })) {
                ForEach(StartLocation.allCases) { Text($0.title).tag($0) }
            }
            Picker("Bring BetterFinder forward", selection: Binding(
                get: { model.hotKeyPreset }, set: { model.hotKeyPreset = $0 })) {
                ForEach(HotKeyPreset.allCases) { Text($0.title).tag($0) }
            }
            if let error = model.hotkeyError {
                Text(error).foregroundStyle(.orange)
            }
            Text("The shortcut works while BetterFinder is running. See Help › Keyboard Shortcuts for the rest.")
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView().tabItem { Label("General", systemImage: "gearshape") }
            FilterSettingsView().tabItem { Label("Filters", systemImage: "line.3.horizontal.decrease.circle") }
            FolderAccessSettings().tabItem { Label("Folder Access", systemImage: "lock.shield") }
        }
        .frame(width: 540, height: 480)
    }
}
