import AppKit
import BetterFinderCore
import Observation

@Observable @MainActor
final class AppModel {
    static let rowLimit = 5_000
    /// A folder with this many recent files in it is shown as one row.
    nonisolated static let burstThreshold = 20

    let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
    @ObservationIgnored let repositories = RepositoryDetector()

    // MARK: Navigation

    var selection: SidebarItem? = .recents(.activity) {
        didSet {
            guard !restoring, selection != oldValue else { return }
            if !navigatingHistory, let oldValue {
                backStack.append(oldValue)
                forwardStack.removeAll()
            }
            if !searchText.isEmpty {
                suppressSearchReload = true
                searchText = ""
            }
            selectedIDs = []
            renameTarget = nil
            showEverything = false
            rememberLocation()
            // Recents and folders keep separate sort orders.
            if (oldValue.map { if case .folder = $0 { true } else { false } } ?? false) != (currentFolder != nil) {
                applyingSort = true
                sortOrder = savedSort()
                applyingSort = false
            }
            reload()
        }
    }

    var backStack: [SidebarItem] = []
    var forwardStack: [SidebarItem] = []
    @ObservationIgnored var navigatingHistory = false

    // MARK: Search & filters

    var searchText = "" {
        didSet {
            guard !restoring, searchText != oldValue else { return }
            if suppressSearchReload { suppressSearchReload = false; return }
            scheduleSearch()
        }
    }
    var searchScope: SearchScope = .current {
        didSet { if !restoring && searchScope != oldValue && isSearching { reload() } }
    }
    var filters: FilterSettings {
        didSet {
            guard !restoring, filters != oldValue else { return }
            save(filters)
            if filters.timeRange != oldValue.timeRange || filters.searchContents != oldValue.searchContents {
                reload()
            } else {
                refilter()
            }
        }
    }
    /// Peek past every noise filter without changing saved settings.
    var showEverything = false {
        didSet { if showEverything != oldValue { refilter() } }
    }

    // MARK: Results

    var rows: [FileRow] = []
    var hiddenCount = 0
    var truncated = false
    var isLoading = false
    var sortOrder: [KeyPathComparator<FileRow>] = [KeyPathComparator(\FileRow.date, order: .reverse)] {
        didSet {
            if !applyingSort { saveSort() }
            if lastRefresh != nil { refilter() }
        }
    }
    @ObservationIgnored var applyingSort = false
    var diagnostics = LoadDiagnostics()
    var filtering = false
    /// Spotlight has results and is converting them (shown as "Reading N results…").
    var collecting = false
    var updating: Bool { isLoading || collecting || filtering }
    var liveRecents: Bool { currentRecents != nil && !usesSpotlightSearch && searchError == nil }

    // MARK: Folder access

    var access: [URL: AccessState] = [:]
    /// The app was rebuilt or replaced while running, so macOS blocks its folder access until relaunch.
    var replacedSinceLaunch = false
    /// Set when the current folder could not be read; permission problems get an access view.
    var folderError: String?
    var folderAccessDenied = false
    @ObservationIgnored var spotlightItems: [FileItem] = []
    @ObservationIgnored var downloadItems: [FileItem] = []
    @ObservationIgnored var directItems: [FileItem] = []
    /// Explains results that came from walking a folder rather than from Spotlight.
    var directSearchNote: String?
    var volumes: [URL] = AppModel.mountedVolumes()
    @ObservationIgnored var downloadsWatcher: FolderWatcher?

    // MARK: Cache and update pacing

    /// True while the table shows rows saved from an earlier visit, before live results arrive.
    var showingCachedRows = false
    var cacheClears = 0
    @ObservationIgnored var recentsCache = CacheStore.load()
    @ObservationIgnored var cacheSaveTask: Task<Void, Never>?
    /// New data arrived while filtering; run once more when the current pass publishes.
    @ObservationIgnored var pendingDataRefilter = false
    @ObservationIgnored var firstRowsSinceLaunch: TimeInterval?
    var selectedIDs: Set<URL> = []
    var previewURL: URL?
    var loadingMessage = ""
    var lastRefresh: Date?
    var searchError: String?
    /// The file operation in progress, if any (one at a time).
    var operation: OperationProgress?
    var transferring: Bool { operation != nil }
    /// A destructive operation waiting for the user to confirm.
    var confirmation: PendingConfirmation?
    var inspectorVisible = false
    @ObservationIgnored var timeoutTask: Task<Void, Never>?
    var loadSequence = 0
    var filterSequence = 0
    var contentQuery: SearchQuery?
    var pinned = (UserDefaults.standard.stringArray(forKey: "pins") ?? []).map { URL(fileURLWithPath: $0) } {
        didSet { UserDefaults.standard.set(pinned.map(\.path), forKey: "pins") }
    }
    var saved = SavedSearch.read() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "saved") }
    }
    var tabs = [BrowserTab()]
    var activeTab = 0
    var restoring = false
    var hotkeyError: String?
    /// Bumped when preferences stored outside observed properties change, so Settings re-reads them.
    var hotKeyRevision = 0

    // MARK: Editing state

    var renameTarget: URL?
    var renameText = ""
    var alertMessage: String?

    var favorites: [URL] {
        didSet { UserDefaults.standard.set(favorites.map(\.path), forKey: "favorites") }
    }

    @ObservationIgnored var rawItems: [FileItem] = []
    @ObservationIgnored var spotlight: SpotlightSearch?
    @ObservationIgnored var watcher: FolderWatcher?
    @ObservationIgnored var searchTask: Task<Void, Never>?
    @ObservationIgnored var filterTask: Task<Void, Never>?
    @ObservationIgnored var generation = 0
    @ObservationIgnored var sourceIsSpotlightSearch = false
    @ObservationIgnored var suppressSearchReload = false
    @ObservationIgnored var pendingSelection: URL?

    init() {
        if let data = UserDefaults.standard.data(forKey: "filters"),
           let saved = try? JSONDecoder().decode(FilterSettings.self, from: data) {
            filters = saved
        } else {
            filters = FilterSettings()
        }
        favorites = (UserDefaults.standard.stringArray(forKey: "favorites") ?? []).map { URL(fileURLWithPath: $0) }
        restoring = true
        selection = initialSelection()
        restoring = false
        applyingSort = true
        sortOrder = savedSort()
        applyingSort = false
        reload()
        refreshAccess()
    }

    // MARK: Derived state

    var currentFolder: URL? {
        if case .folder(let url) = selection { return url }
        return nil
    }

    var currentRecents: RecentsKind? {
        if case .recents(let kind) = selection { return kind }
        return nil
    }

    var query: SearchQuery { SearchQuery(searchText) }
    var isSearching: Bool { !query.isEmpty }
    /// Searching a folder (recursively) or everywhere goes to Spotlight; searching recents filters in place.
    var usesSpotlightSearch: Bool { isSearching && (searchScope == .everywhere || currentFolder != nil) }

    var locations: [URL] {
        let fm = FileManager.default
        var urls = [home] + ["Desktop", "Documents", "Downloads"].map { home.appendingPathComponent($0) }
        let iCloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        if fm.fileExists(atPath: iCloud.path) { urls.append(iCloud) }
        urls.append(URL(fileURLWithPath: "/Applications"))
        return urls
    }

    func displayName(for url: URL) -> String {
        if url == home { return NSUserName() }
        if url.lastPathComponent == "com~apple~CloudDocs" { return "iCloud Drive" }
        return FileManager.default.displayName(atPath: url.path)
    }

    var title: String {
        if isSearching { return "Searching “\(searchText)”" }
        switch selection {
        case .recents(let kind): return kind.title
        case .folder(let url): return displayName(for: url)
        case nil: return "BetterFinder"
        }
    }

    var subtitle: String {
        if usesSpotlightSearch {
            return searchScope == .everywhere ? "Entire Home" : currentFolder.map { $0.abbreviatedPath(home: home) } ?? ""
        }
        switch selection {
        case .recents: return "Recents · " + filters.timeRange.title
        case .folder(let url): return url.abbreviatedPath(home: home)
        case nil: return ""
        }
    }

    var dateColumnTitle: String {
        if let kind = currentRecents, !usesSpotlightSearch { return kind.dateTitle }
        return "Modified"
    }

    var selectedURLs: [URL] { ordered(selectedIDs) }

    /// The given rows in on-screen order.
    func ordered(_ ids: Set<URL>) -> [URL] {
        rows.map(\.id).filter(ids.contains)
    }

    func save(_ filters: FilterSettings) {
        if let data = try? JSONEncoder().encode(filters) {
            UserDefaults.standard.set(data, forKey: "filters")
        }
    }
}
