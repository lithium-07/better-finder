import AppKit
import BetterFinderCore
import Observation
import UniformTypeIdentifiers

enum SidebarItem: Hashable {
    case recents(RecentsKind)
    case folder(URL)
}

enum SearchScope: Hashable {
    case current, everywhere
}

/// One table row: a file plus precomputed, sortable display values.
struct FileRow: Identifiable, Hashable, Sendable {
    let item: FileItem
    let date: Date
    let activity: String
    let dateText: String
    let kind: String
    let location: String
    let size: Int64
    let sizeText: String
    /// Set when this row stands for a collapsed burst of files in a folder.
    let groupCount: Int?

    var id: URL { item.url }
    var name: String { item.name }

    init(item: FileItem, date: Date?, home: URL, groupCount: Int? = nil, kindFilter: RecentsKind? = nil) {
        self.activity = groupCount != nil ? "Grouped" : (kindFilter == .activity
            ? RecentsKind.activity.latestEvent(for: item, home: home)?.label ?? "—"
            : kindFilter?.title ?? "Modified")
        self.item = item
        self.date = date ?? .distantPast
        self.dateText = FileRow.format(date)
        self.groupCount = groupCount
        self.kind = groupCount.map { "\($0.formatted()) files" } ?? item.category.kindLabel
        self.location = item.parentURL.abbreviatedPath(home: home)
        self.size = item.isBrowsableFolder ? -1 : (item.size ?? 0)
        self.sizeText = item.isBrowsableFolder || item.size == nil
            ? "—" : ByteCountFormatter.string(fromByteCount: item.size ?? 0, countStyle: .file)
    }

    static func format(_ date: Date?) -> String {
        guard let date else { return "—" }
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) { return "Today, \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday, \(time)" }
        if let days = calendar.dateComponents([.day], from: date, to: Date()).day, days < 6, days >= 0 {
            return date.formatted(.dateTime.weekday(.wide)) + ", " + time
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

@Observable @MainActor
final class AppModel {
    static let rowLimit = 5_000
    /// A folder with this many recent files in it is shown as one row.
    nonisolated static let burstThreshold = 20

    let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
    @ObservationIgnored private let repositories = RepositoryDetector()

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
            reload()
        }
    }

    var backStack: [SidebarItem] = []
    var forwardStack: [SidebarItem] = []
    @ObservationIgnored private var navigatingHistory = false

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

    private(set) var rows: [FileRow] = []
    private(set) var hiddenCount = 0
    private(set) var truncated = false
    private(set) var isLoading = false
    var sortOrder: [KeyPathComparator<FileRow>] = [KeyPathComparator(\FileRow.date, order: .reverse)] {
        didSet { if lastRefresh != nil { refilter() } }
    }
    var selectedIDs: Set<URL> = []
    var previewURL: URL?
    private(set) var collecting = false
    private(set) var filtering = false
    var updating: Bool { isLoading || collecting || filtering }
    var liveRecents: Bool { currentRecents != nil && !usesSpotlightSearch && searchError == nil }
    private(set) var loadingMessage = ""
    var lastRefresh: Date?
    var searchError: String?
    var transferring = false
    var inspectorVisible = false
    @ObservationIgnored private var timeoutTask: Task<Void, Never>?
    private var loadSequence = 0
    private var filterSequence = 0
    private var contentQuery: SearchQuery?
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

    // MARK: Editing state

    var renameTarget: URL?
    var renameText = ""
    var alertMessage: String?

    var favorites: [URL] {
        didSet { UserDefaults.standard.set(favorites.map(\.path), forKey: "favorites") }
    }

    @ObservationIgnored private var rawItems: [FileItem] = []
    @ObservationIgnored private var spotlight: SpotlightSearch?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var filterTask: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var sourceIsSpotlightSearch = false
    @ObservationIgnored private var suppressSearchReload = false
    @ObservationIgnored private var pendingSelection: URL?

    init() {
        if let data = UserDefaults.standard.data(forKey: "filters"),
           let saved = try? JSONDecoder().decode(FilterSettings.self, from: data) {
            filters = saved
        } else {
            filters = FilterSettings()
        }
        favorites = (UserDefaults.standard.stringArray(forKey: "favorites") ?? []).map { URL(fileURLWithPath: $0) }
        reload()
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

    // MARK: Loading

    func reload() {
        searchTask?.cancel()
        filterTask?.cancel()
        timeoutTask?.cancel()
        selectedIDs = []
        previewURL = nil
        rows = []
        hiddenCount = 0
        truncated = false
        lastRefresh = nil
        searchError = nil
        generation += 1
        let gen = generation
        spotlight?.stop()
        spotlight = nil
        watcher = nil
        rawItems = []
        collecting = false
        filtering = false
        isLoading = true
        loadingMessage = "Searching Spotlight…"
        contentQuery = filters.searchContents && isSearching ? query : nil
        sourceIsSpotlightSearch = usesSpotlightSearch

        if usesSpotlightSearch || contentQuery != nil {
            let scope = searchScope == .everywhere ? home : (currentFolder ?? home)
            startSpotlight(SpotlightQueries.search(query, contents: filters.searchContents), scope: scope, gen: gen)
        } else if let kind = currentRecents {
            let since = filters.timeRange.cutoff()
            startSpotlight(SpotlightQueries.recents(kind, since: since), scope: home, gen: gen)
        } else if let folder = currentFolder {
            loadingMessage = "Reading folder…"
            loadFolder(folder, gen: gen)
            watcher = FolderWatcher(url: folder) { [weak self] in
                guard let self, self.generation == gen else { return }
                self.loadFolder(folder, gen: gen)
            }
        } else { isLoading = false }
    }

    private func startSpotlight(_ queryString: String, scope: URL, gen: Int) {
        let search = SpotlightSearch(queryString: queryString, scope: scope, onCollect: { [weak self] count in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.collecting = true
                self.loadingMessage = "Reading \(count.formatted()) Spotlight results…"
            }
        }, onFailure: { [weak self] message in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.collecting = false
                self.timeoutTask?.cancel()
                self.searchError = message
                self.isLoading = false
            }
        }) { [weak self] items in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.collecting = false
                self.timeoutTask?.cancel()
                self.searchError = nil
                self.lastRefresh = Date()
                self.rawItems = items
                self.refilter()
            }
        }
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.generation == gen, self.lastRefresh == nil else { return }
            self.collecting = false
            self.searchError = "Spotlight is taking longer than expected. Check indexing and access, or retry."
            self.isLoading = false
        }
        spotlight = search
        search.start()
    }

    private func loadFolder(_ folder: URL, gen: Int) {
        loadSequence += 1
        let sequence = loadSequence
        Task.detached(priority: .userInitiated) {
            let result = Result { try FolderLoader.load(folder) }
            await MainActor.run {
                guard self.generation == gen, self.loadSequence == sequence else { return }
                switch result {
                case .success(let items):
                    self.lastRefresh = Date()
                    self.rawItems = items
                case .failure(let error):
                    self.rawItems = []
                    self.isLoading = false
                    self.rows = []
                    self.alertMessage = "Couldn’t open \(folder.lastPathComponent): \(error.localizedDescription)"
                }
                self.refilter()
            }
        }
    }

    func refilter() {
        filterTask?.cancel()
        guard lastRefresh != nil else { return }
        let gen = generation
        let items = rawItems
        filtering = true
        if !collecting { loadingMessage = "Filtering and sorting \(items.count.formatted()) items…" }
        filterSequence += 1
        let sequence = filterSequence
        let settings = filters.adjusted(for: query, browsing: currentFolder != nil && !isSearching, peek: showEverything)
        let matched = contentQuery == self.query
        let folderScope = sourceIsSpotlightSearch && searchScope == .everywhere ? nil : currentFolder
        let query = self.query
        let applyQuery = isSearching
        let home = home
        let repositories = repositories
        let context = FilterContext(home: home, root: folderScope) { repositories.isRepositoryRoot($0) }
        let kind = sourceIsSpotlightSearch ? nil : currentRecents
        let cutoff = filters.timeRange.cutoff()
        let order = sortOrder
        let limit = Self.rowLimit
        let collapse = settings.collapseBursts && kind != nil && kind != .opened && !applyQuery

        filterTask = Task.detached(priority: .userInitiated) {
            var kept: [(FileItem, Date?)] = []
            var hidden = 0
            for item in items {
                if Task.isCancelled { return }
                var date = item.modified
                if let kind {
                    if item.isBrowsableFolder && !kind.includesFolders { continue }
                    guard let relevant = kind.relevantDate(for: item, home: home) else { continue }
                    if let cutoff, relevant < cutoff { continue }
                    date = relevant
                }
                if applyQuery && !query.matches(item, spotlightMatchedTerms: matched) { continue }
                guard settings.allows(item, context: context) else { hidden += 1; continue }
                kept.append((item, date))
            }
            var rows: [FileRow]
            if collapse {
                let entries = kept.map { ($0.0, $0.1 ?? .distantPast) }
                rows = BurstGrouping.collapse(entries, home: home, threshold: Self.burstThreshold).map {
                    FileRow(item: $0.item, date: $0.date, home: home, groupCount: $0.groupCount, kindFilter: kind)
                }
            } else {
                rows = kept.map { FileRow(item: $0.0, date: $0.1, home: home, kindFilter: kind) }
            }
            if Task.isCancelled { return }
            // A real folder and its synthetic group can both appear in Downloaded.
            // Prefer the protected group so a URL always identifies just one row.
            let groups = Set(rows.compactMap { $0.groupCount == nil ? nil : $0.id })
            if !groups.isEmpty { rows.removeAll { $0.groupCount == nil && groups.contains($0.id) } }
            let truncated = rows.count > limit
            let finalRows = ResultPolicy.page(rows, limit: limit) { a, b in
                for comparator in order {
                    let result = comparator.compare(a, b)
                    if result != .orderedSame { return result == .orderedAscending }
                }
                return a.item.path < b.item.path
            }
            if Task.isCancelled { return }
            let hiddenCount = hidden
            await MainActor.run {
                guard self.generation == gen, self.filterSequence == sequence else { return }
                self.filtering = false
                self.rows = finalRows
                self.hiddenCount = hiddenCount
                self.truncated = truncated
                self.isLoading = false
                if let pending = self.pendingSelection, finalRows.contains(where: { $0.id == pending }) {
                    self.selectedIDs = [pending]
                    self.pendingSelection = nil
                } else {
                    self.selectedIDs.formIntersection(finalRows.map(\.id))
                }
            }
        }
    }

    private func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            if usesSpotlightSearch || sourceIsSpotlightSearch || filters.searchContents { reload() } else { refilter() }
        }
    }

    private func save(_ filters: FilterSettings) {
        if let data = try? JSONEncoder().encode(filters) {
            UserDefaults.standard.set(data, forKey: "filters")
        }
    }

    // MARK: Navigation actions

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        if let current = selection { forwardStack.append(current) }
        navigatingHistory = true
        selection = previous
        navigatingHistory = false
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let current = selection { backStack.append(current) }
        navigatingHistory = true
        selection = next
        navigatingHistory = false
    }

    func goToEnclosingFolder() {
        guard let folder = currentFolder, folder.path != "/" else { return }
        pendingSelection = folder
        selection = .folder(folder.deletingLastPathComponent())
    }

    func showInEnclosingFolder(_ url: URL) {
        pendingSelection = url.standardizedFileURL
        let parent = url.deletingLastPathComponent().standardizedFileURL
        if selection == .folder(parent) { reload() } else { selection = .folder(parent) }
    }

    func toggleCategory(_ category: FileCategory) {
        if filters.categories.contains(category) {
            filters.categories.remove(category)
        } else {
            filters.categories.insert(category)
        }
    }

    func item(for url: URL) -> FileItem? {
        rows.first { $0.id == url }?.item
    }

    // MARK: File actions

    func open(_ urls: [URL]) {
        if urls.count == 1, let url = urls.first, isBrowsableFolder(url) {
            selection = .folder(url.standardizedFileURL)
            return
        }
        for url in urls { NSWorkspace.shared.open(url) }
    }

    func openSelection() { open(selectedURLs) }

    private func isBrowsableFolder(_ url: URL) -> Bool {
        if let item = item(for: url) { return item.isBrowsableFolder }
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    func revealInFinder(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func toggleQuickLook() {
        if previewURL != nil {
            previewURL = nil
        } else {
            previewURL = selectedURLs.first
        }
    }

    func copyPaths(_ urls: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
    }

    func copyFilesToPasteboard(_ urls: [URL]) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(urls as [NSURL])
    }

    func beginRename(_ url: URL? = nil) {
        guard let target = url ?? (selectedURLs.count == 1 ? selectedURLs.first : nil) else { return }
        guard canAct([target]) else { return }
        renameTarget = target
        renameText = target.lastPathComponent
    }

    func commitRename() {
        guard let target = renameTarget else { return }
        renameTarget = nil
        guard !isGroup(target), !transferring else { return }
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, newName != target.lastPathComponent else { return }
        guard !newName.contains("/") else {
            alertMessage = "Names can’t contain “/”."
            return
        }
        let destination = target.deletingLastPathComponent().appendingPathComponent(newName)
        perform("rename") {
            try FileManager.default.moveItem(at: target, to: destination)
            self.pendingSelection = destination.standardizedFileURL
        }
    }

    func trash(_ urls: [URL]) {
        guard canAct(urls) else { return }
        background("move to Trash") {
            for url in urls { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        }
    }

    func trashSelection() { trash(selectedURLs) }

    func duplicate(_ urls: [URL]) {
        guard canAct(urls) else { return }
        background("duplicate") {
            for url in urls {
                let copy = FileNaming.unique(url.lastPathComponent, in: url.deletingLastPathComponent(), suffix: " copy")
                try FileManager.default.copyItem(at: url, to: copy)
            }
        }
    }

    func newFolder() {
        guard !transferring, let folder = currentFolder else { return }
        let url = FileNaming.unique("untitled folder", in: folder)
        perform("create a folder") {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            self.pendingSelection = url.standardizedFileURL
            // The new directory is not in the asynchronous folder snapshot yet.
            self.renameTarget = url
            self.renameText = url.lastPathComponent
        }
    }

    /// Moves (or copies) items into `folder`, never overwriting: clashes get " 2", " 3"…
    func transfer(_ urls: [URL], to folder: URL, copy: Bool) {
        guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && !isGroup($0) }) else { return }
        let items = urls.filter { $0.deletingLastPathComponent().standardizedFileURL != folder.standardizedFileURL || copy }
        guard !items.isEmpty else { return }
        background(copy ? "copy" : "move") {
            for url in items {
                if folder.isInside(url) { throw CocoaError(.fileWriteInvalidFileName) }
                let destination = FileNaming.unique(url.lastPathComponent, in: folder)
                if copy {
                    try FileManager.default.copyItem(at: url, to: destination)
                } else {
                    try FileManager.default.moveItem(at: url, to: destination)
                }
            }
        }
    }

    /// Drag-and-drop: hold Option to copy instead of move.
    @discardableResult
    func drop(_ urls: [URL], into folder: URL) -> Bool {
        guard !transferring, !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && !isGroup($0) }) else { return false }
        transfer(urls, to: folder, copy: NSEvent.modifierFlags.contains(.option))
        return true
    }

    func chooseFolderAndTransfer(_ urls: [URL], copy: Bool) {
        guard canAct(urls) else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = copy ? "Copy Here" : "Move Here"
        panel.message = "\(copy ? "Copy" : "Move") \(urls.count) item\(urls.count == 1 ? "" : "s") to…"
        if panel.runModal() == .OK, let folder = panel.url {
            transfer(urls, to: folder, copy: copy)
        }
    }

    func paste(_ providers: [NSItemProvider]) {
        guard let folder = currentFolder else { return }
        let urls = NSPasteboard.general.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        transfer(urls, to: folder, copy: true)
    }

    func addFavorite(_ url: URL) {
        let url = url.standardizedFileURL
        if !favorites.contains(url) { favorites.append(url) }
    }

    func addFavoriteFromPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Add to Favorites"
        if panel.runModal() == .OK { panel.urls.forEach(addFavorite) }
    }

    func removeFavorite(_ url: URL) {
        favorites.removeAll { $0 == url }
    }

    func exclude(_ folder: URL) {
        let path = folder.standardizedFileURL.path
        if !filters.excludedPaths.contains(path) { filters.excludedPaths.append(path) }
    }

    func isGroup(_ url: URL) -> Bool {
        rows.contains { $0.id == url && $0.groupCount != nil }
    }

    func canAct(_ urls: [URL]) -> Bool {
        !transferring && ResultPolicy.permitsActions(urls, visible: Set(rows.map(\.id)),
            groups: Set(rows.compactMap { $0.groupCount == nil ? nil : $0.id }))
    }

    private func background(_ action: String, _ work: @escaping @Sendable () throws -> Void) {
        guard !transferring else { return }
        transferring = true
        Task {
            defer { transferring = false }
            do { try await Task.detached(priority: .userInitiated, operation: work).value }
            catch { alertMessage = "Couldn’t \(action): \(error.localizedDescription). Some items may already have completed." }
            reload()
        }
    }

    private func perform(_ action: String, _ body: () throws -> Void) {
        do {
            try body()
        } catch {
            alertMessage = "Couldn’t \(action): \(error.localizedDescription)"
        }
        // Spotlight-backed views update on their own; folder views have a watcher, but be prompt.
        if currentFolder != nil && !sourceIsSpotlightSearch, let folder = currentFolder {
            loadFolder(folder, gen: generation)
        }
    }
}
