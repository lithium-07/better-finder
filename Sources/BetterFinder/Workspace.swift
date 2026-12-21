import SwiftUI
import BetterFinderCore
import Carbon.HIToolbox

struct BrowserTab: Identifiable {
    let id = UUID()
    var location: SidebarItem? = .recents(.activity)
    var text = ""
    var scope = SearchScope.current
    var back: [SidebarItem] = []
    var forward: [SidebarItem] = []
    var filters = FilterSettings()
    var title: String {
        if !text.isEmpty { return text }
        switch location {
        case .folder(let url): return url.lastPathComponent
        case .recents(let kind): return kind.title
        case nil: return "New Tab"
        }
    }
}

struct SavedSearch: Codable, Identifiable {
    var id = UUID()
    let text: String
    let path: String?
    let kind: RecentsKind?
    let everywhere: Bool
    let filters: FilterSettings
    static func read() -> [Self] {
        guard let data = UserDefaults.standard.data(forKey: "saved") else { return [] }
        return (try? JSONDecoder().decode([Self].self, from: data)) ?? []
    }
}

extension AppModel {
    func saveSearch() {
        guard isSearching else { return }
        saved.append(SavedSearch(text: searchText, path: currentFolder?.path, kind: currentRecents,
                                 everywhere: searchScope == .everywhere, filters: filters))
    }

    func restore(_ search: SavedSearch) {
        var tab = BrowserTab()
        tab.location = search.path.map { SidebarItem.folder(URL(fileURLWithPath: $0, isDirectory: true)) }
            ?? .recents(search.kind ?? .activity)
        tab.text = search.text
        tab.scope = search.everywhere ? .everywhere : .current
        tab.filters = search.filters
        apply(tab)
    }

    func switchTab(_ index: Int) {
        guard tabs.indices.contains(index), index != activeTab else { return }
        tabs[activeTab] = BrowserTab(location: selection, text: searchText, scope: searchScope,
                                     back: backStack, forward: forwardStack, filters: filters)
        activeTab = index
        apply(tabs[index])
    }

    func newTab() {
        var tab = BrowserTab()
        tab.filters = filters
        tabs.append(tab)
        switchTab(tabs.count - 1)
    }

    func closeTab() {
        guard tabs.count > 1 else { return }
        tabs.remove(at: activeTab)
        activeTab = min(activeTab, tabs.count - 1)
        apply(tabs[activeTab])
    }

    private func apply(_ tab: BrowserTab) {
        renameTarget = nil
        restoring = true
        selection = tab.location
        searchText = tab.text
        searchScope = tab.scope
        backStack = tab.back
        forwardStack = tab.forward
        var settings = tab.filters
        settings.excludedPaths = filters.excludedPaths
        filters = settings
        showEverything = false
        restoring = false
        reload()
    }
}

struct WorkspaceBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if model.tabs.count > 1 {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(model.tabs.indices, id: \.self) { i in
                            Button(i == model.activeTab ? model.title : model.tabs[i].title) { model.switchTab(i) }
                                .buttonStyle(.bordered)
                                .tint(i == model.activeTab ? Color.accentColor : Color.secondary)
                        }
                        Button { model.closeTab() } label: { Image(systemName: "xmark") }.help("Close current tab")
                    }
                }
            }
            if let folder = model.currentFolder {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Array(folder.pathComponents.enumerated()), id: \.offset) { index, component in
                            if index > 0 { Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                            Button(component) {
                                let path = NSString.path(withComponents: Array(folder.pathComponents.prefix(index + 1)))
                                model.selection = .folder(URL(fileURLWithPath: path, isDirectory: true))
                            }.buttonStyle(.link)
                        }
                    }
                }
            }
        }.padding(.horizontal, 10)
    }
}

struct FileInspector: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let row = model.rows.first(where: { model.selectedIDs.contains($0.id) }) {
            Form {
                Section("File") {
                    Text(row.name).font(.headline)
                    Text(row.item.path).textSelection(.enabled)
                    LabeledContent("Kind", value: row.kind)
                    LabeledContent("Size", value: row.sizeText)
                }
                Section("Activity") {
                    LabeledContent("Opened", value: FileRow.format(row.item.lastOpened))
                    LabeledContent("Added", value: FileRow.format(row.item.added))
                    LabeledContent("Downloaded", value: FileRow.format(row.item.downloaded))
                    LabeledContent("Created", value: FileRow.format(row.item.created))
                    LabeledContent("Modified", value: FileRow.format(row.item.modified))
                    if let source = row.item.whereFrom, let host = URL(string: source)?.host {
                        LabeledContent("Source", value: host)
                    }
                }
                Button("Reveal in Finder") { model.revealInFinder([row.id]) }
            }.formStyle(.grouped)
        } else { Text("Select a file to inspect").foregroundStyle(.secondary) }
    }
}

// Register only the chosen chord. No keyboard monitoring or Accessibility permission.
@MainActor
final class GlobalShortcut {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    func register() -> Bool {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var identifier = EventHotKeyID(signature: 0, id: 0)
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr,
                identifier.signature == 0x42464E44 else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?.makeKeyAndOrderFront(nil)
            }
            return noErr
        }, 1, &event, nil, &handler)
        guard installed == noErr else { return false }
        return RegisterEventHotKey(UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: 0x42464E44, id: 1), GetApplicationEventTarget(), 0, &hotKey) == noErr
    }
}
