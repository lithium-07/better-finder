import AppKit
import BetterFinderCore

/// Where a new window starts.
enum StartLocation: String, CaseIterable, Identifiable {
    case activity, opened, downloaded, home, downloads, last
    var id: String { rawValue }
    var title: String {
        switch self {
        case .activity: "Recents · All Activity"
        case .opened: "Recents · Opened"
        case .downloaded: "Recents · Downloaded"
        case .home: "Home folder"
        case .downloads: "Downloads folder"
        case .last: "Where I left off"
        }
    }
}

extension AppModel {
    // MARK: Start location

    var startLocation: StartLocation {
        get { StartLocation(rawValue: UserDefaults.standard.string(forKey: "startLocation") ?? "") ?? .activity }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "startLocation") }
    }

    func initialSelection() -> SidebarItem {
        switch startLocation {
        case .activity: return .recents(.activity)
        case .opened: return .recents(.opened)
        case .downloaded: return .recents(.downloaded)
        case .home: return .folder(home)
        case .downloads: return .folder(downloadsURL)
        case .last:
            let defaults = UserDefaults.standard
            if let kind = defaults.string(forKey: "lastRecents").flatMap(RecentsKind.init(rawValue:)) { return .recents(kind) }
            if let path = defaults.string(forKey: "lastFolder"), FileManager.default.fileExists(atPath: path) {
                return .folder(URL(fileURLWithPath: path, isDirectory: true))
            }
            return .recents(.activity)
        }
    }

    func rememberLocation() {
        let defaults = UserDefaults.standard
        switch selection {
        case .recents(let kind):
            defaults.set(kind.rawValue, forKey: "lastRecents")
            defaults.removeObject(forKey: "lastFolder")
        case .folder(let url):
            defaults.set(url.path, forKey: "lastFolder")
            defaults.removeObject(forKey: "lastRecents")
        case nil: break
        }
    }

    // MARK: Sort order (remembered separately for Recents and folders)

    private var sortDefaultsKey: String { currentFolder == nil ? "sort.recents" : "sort.folder" }

    func savedSort() -> [KeyPathComparator<FileRow>] {
        let fallback = currentFolder == nil ? SortPreference.recentsDefault : SortPreference.folderDefault
        let pref = UserDefaults.standard.data(forKey: sortDefaultsKey)
            .flatMap { try? JSONDecoder().decode(SortPreference.self, from: $0) } ?? fallback
        return [Self.comparator(for: pref)]
    }

    func saveSort() {
        guard let first = sortOrder.first, let pref = Self.preference(for: first) else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(pref), forKey: sortDefaultsKey)
    }

    static func comparator(for pref: SortPreference) -> KeyPathComparator<FileRow> {
        let order: SortOrder = pref.ascending ? .forward : .reverse
        switch pref.key {
        case .name: return KeyPathComparator(\FileRow.name, comparator: .localizedStandard, order: order)
        case .date: return KeyPathComparator(\FileRow.date, order: order)
        case .activity: return KeyPathComparator(\FileRow.activity, comparator: .localizedStandard, order: order)
        case .kind: return KeyPathComparator(\FileRow.kind, comparator: .localizedStandard, order: order)
        case .location: return KeyPathComparator(\FileRow.location, comparator: .localizedStandard, order: order)
        case .size: return KeyPathComparator(\FileRow.size, order: order)
        }
    }

    static func preference(for comparator: KeyPathComparator<FileRow>) -> SortPreference? {
        let keys: [(PartialKeyPath<FileRow>, SortPreference.Key)] = [
            (\FileRow.name, .name), (\FileRow.date, .date), (\FileRow.activity, .activity),
            (\FileRow.kind, .kind), (\FileRow.location, .location), (\FileRow.size, .size),
        ]
        guard let key = keys.first(where: { $0.0 == comparator.keyPath })?.1 else { return nil }
        return SortPreference(key: key, ascending: comparator.order == .forward)
    }

    // MARK: Global shortcut

    var hotKeyPreset: HotKeyPreset {
        get { HotKeyPreset.saved }
        set { applyHotKey(newValue) }
    }

    func applyHotKey(_ preset: HotKeyPreset) {
        UserDefaults.standard.set(preset.rawValue, forKey: "hotKey")
        hotkeyError = GlobalShortcut.shared.apply(preset) ? nil : "Shortcut \(preset.title) is in use by another app"
        hotKeyRevision += 1
    }

    // MARK: Pins

    var pinLabels: [URL: String] { DisplayLabels.disambiguated(pinned) }

    func openPin(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            alertMessage = "“\(url.lastPathComponent)” is no longer at \(url.deletingLastPathComponent().abbreviatedPath(home: home)). "
                + "It may have been moved or deleted. Pins follow paths, so pin it again from its new location."
            return
        }
        open([url])
    }
}
