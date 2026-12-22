import AppKit
import BetterFinderCore
import os

/// Timing only, never names or paths.
let performanceLog = Logger(subsystem: "com.betterfinder.app", category: "performance")

extension AppModel {
    // MARK: Loading

    /// Restarts the current view's sources. `preservingRows` keeps the visible rows and selection
    /// until fresh results replace them (refreshes of the same view: ⇧⌘R, access changes, wake).
    func reload(preservingRows: Bool = false) {
        searchTask?.cancel()
        filterTask?.cancel()
        timeoutTask?.cancel()
        pendingDataRefilter = false
        if !preservingRows {
            selectedIDs = []
            previewURL = nil
            rows = []
            hiddenCount = 0
            truncated = false
        }
        showingCachedRows = false
        lastRefresh = nil
        searchError = nil
        generation += 1
        let gen = generation
        diagnostics = LoadDiagnostics(source: diagnosticSource)
        spotlight?.stop()
        spotlight = nil
        watcher = nil
        downloadsWatcher = nil
        rawItems = []
        spotlightItems = []
        downloadItems = []
        directItems = []
        directSearchNote = nil
        collecting = false
        filtering = false
        folderError = nil
        folderAccessDenied = false
        isLoading = true
        loadingMessage = "Searching Spotlight…"
        contentQuery = filters.searchContents && isSearching ? query : nil
        sourceIsSpotlightSearch = usesSpotlightSearch

        if !preservingRows { showCachedRows() }

        if usesSpotlightSearch || contentQuery != nil {
            let scope = searchScope == .everywhere ? home : (currentFolder ?? home)
            let queryString = SpotlightQueries.search(query, contents: filters.searchContents)
            let query = self.query
            loadingMessage = "Finding matching folders…"
            if needsDirectSearch(scope) { startDirectSearch(query, in: scope, gen: gen) }
            Task.detached(priority: .userInitiated) {
                let scopes = SpotlightScopes.resolve(query, in: scope)
                await MainActor.run {
                    guard self.generation == gen else { return }
                    self.loadingMessage = "Searching Spotlight…"
                    self.startSpotlight(queryString, scopes: scopes, gen: gen)
                }
            }
        } else if let kind = currentRecents {
            let since = filters.timeRange.cutoff()
            startSpotlight(SpotlightQueries.recents(kind, since: since), scopes: [home], gen: gen)
            if kind != .opened && accessState(for: downloadsURL) == .granted { startDownloadsReader(gen: gen) }
        } else if let folder = currentFolder {
            loadingMessage = "Reading folder…"
            loadFolder(folder, gen: gen)
            watcher = FolderWatcher(url: folder) { [weak self] in
                guard let self, self.generation == gen else { return }
                self.loadFolder(folder, gen: gen)
            }
        } else { isLoading = false }
    }

    func startSpotlight(_ queryString: String, scopes: [URL], gen: Int) {
        var lastSequence = 0
        let search = SpotlightSearch(queryString: queryString, scopes: scopes, onCollect: { [weak self] count in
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
                self.diagnostics.error = message
                self.isLoading = false
            }
        }) { [weak self] snapshot in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                // Tasks hopping to the main actor can run out of order; never let an older
                // snapshot replace a newer one.
                guard snapshot.sequence > lastSequence else {
                    self.diagnostics.staleSnapshotsDropped += 1
                    return
                }
                self.collecting = false
                lastSequence = snapshot.sequence
                self.timeoutTask?.cancel()
                self.searchError = nil
                self.diagnostics.error = nil
                self.diagnostics.snapshotsReceived += 1
                self.diagnostics.lastSnapshot = snapshot.sequence
                self.diagnostics.lastCollectSeconds = snapshot.collectSeconds
                if self.diagnostics.firstResultsAfter == nil { self.diagnostics.firstResultsAfter = snapshot.sinceStart }
                let shownBefore = self.lastRefresh != nil
                self.lastRefresh = Date()
                self.spotlightItems = snapshot.items
                // Busy files the filters hide (logs, caches) change every few seconds; re-running the
                // whole pipeline for them would cost CPU without changing a single row.
                if shownBefore, let changes = snapshot.changes, let delta = self.invisibleDelta(changes) {
                    self.diagnostics.invisibleUpdatesSkipped += 1
                    self.hiddenCount += delta.hidden
                    self.diagnostics.stats = self.diagnostics.stats.applying(delta)
                    self.combineSources(refilter: false)
                } else {
                    self.combineSources()
                }
            }
        }
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.generation == gen, self.lastRefresh == nil else { return }
            self.collecting = false
            self.searchError = "Spotlight is taking longer than expected. Check indexing and access, or retry."
            self.diagnostics.error = self.searchError
            self.isLoading = false
        }
        spotlight = search
        search.start()
    }

    func loadFolder(_ folder: URL, gen: Int) {
        loadSequence += 1
        let sequence = loadSequence
        Task.detached(priority: .userInitiated) {
            let result = Result { try FolderLoader.load(folder) }
            let replaced: Bool
            if case .failure(let error) = result, FolderAccess.isPermissionError(error) {
                replaced = FolderAccess.replacedSinceLaunch()
            } else {
                replaced = false
            }
            await MainActor.run {
                guard self.generation == gen, self.loadSequence == sequence else { return }
                switch result {
                case .success(let items):
                    self.lastRefresh = Date()
                    self.folderError = nil
                    self.folderAccessDenied = false
                    self.rawItems = items
                case .failure(let error):
                    self.rawItems = []
                    self.isLoading = false
                    self.rows = []
                    self.folderAccessDenied = FolderAccess.isPermissionError(error)
                    if replaced { self.replacedSinceLaunch = true }
                    self.folderError = self.folderAccessDenied
                        ? "BetterFinder isn’t allowed to read “\(self.displayName(for: folder))”."
                        : "Couldn’t open “\(folder.lastPathComponent)”: \(error.localizedDescription)"
                    self.diagnostics.error = self.folderAccessDenied ? "Folder access denied" : "Folder unreadable"
                }
                self.refilter()
            }
        }
    }

    /// Reads ~/Downloads directly and keeps watching it, so new downloads appear immediately.
    func startDownloadsReader(gen: Int) {
        let downloads = downloadsURL
        let cutoff = filters.timeRange.cutoff()
        func read() {
            Task.detached(priority: .userInitiated) {
                let items = DownloadsReader.read(downloads, since: cutoff)
                await MainActor.run {
                    guard self.generation == gen else { return }
                    self.downloadItems = items
                    self.combineSources()
                }
            }
        }
        read()
        downloadsWatcher = FolderWatcher(url: downloads) { [weak self] in
            guard let self, self.generation == gen else { return }
            read()
        }
    }

    /// Merges Spotlight with direct reads and drops files in folders the user has not allowed.
    /// Bursts of updates are coalesced: while a filtering pass runs, newer data waits for it to
    /// publish instead of cancelling it, so continuous changes cannot starve the table.
    /// How the hidden counts change when `changes` cannot affect the rows, or nil. Also nil when a
    /// change touches a file that merging (Downloads, direct search) or revoked access treats specially,
    /// or while filtering: the counts then come from the next full run.
    func invisibleDelta(_ changes: [ItemChange]) -> PipelineStats? {
        guard !filtering, !changes.isEmpty else { return nil }
        let special = Set((downloadItems + directItems).map(\.path))
        let denied = deniedLocations.map { $0.standardizedFileURL.path }
        for change in changes {
            for item in [change.old, change.new].compactMap({ $0 }) {
                if special.contains(item.path) || denied.contains(where: { item.isInside(path: $0) }) { return nil }
            }
        }
        return ResultsPipeline.invisibleDelta(changes, input: pipelineInput())
    }

    func combineSources(refilter shouldRefilter: Bool = true) {
        let merged = SnapshotMerge.merge(spotlight: spotlightItems, supplement: downloadItems + directItems)
        rawItems = SnapshotMerge.removing(merged, under: deniedLocations)
        if lastRefresh == nil && !rawItems.isEmpty { lastRefresh = Date() }
        guard shouldRefilter else { return }
        if filtering && filterTask != nil {
            pendingDataRefilter = true
        } else {
            refilter()
        }
    }

    /// Live queries only matter while someone can see them.
    func setLiveUpdatesPaused(_ paused: Bool) {
        spotlight?.setPaused(paused)
    }

    // MARK: Cache

    var cacheKey: String? {
        guard let kind = currentRecents, !isSearching, !filters.searchContents else { return nil }
        return "\(kind.rawValue).\(filters.timeRange.rawValue)"
    }

    /// Shows the rows saved from the last visit to this Recents view, if any, while live results load.
    func showCachedRows() {
        guard let key = cacheKey, let entries = recentsCache.views[key], !entries.isEmpty else { return }
        let denied = deniedLocations.map { $0.standardizedFileURL.path }
        let kind = currentRecents
        rows = entries
            .filter { entry in !denied.contains { entry.item.isInside(path: $0) } }
            .map { FileRow(item: $0.item, date: $0.date, home: home, groupCount: $0.groupCount, kindFilter: kind) }
            .sorted(using: sortOrder)
        showingCachedRows = !rows.isEmpty
        diagnostics.cachedRowsAfter = Date().timeIntervalSince(diagnostics.startedAt)
        noteFirstRows()
    }

    func storeInCache(_ rows: [FileRow]) {
        guard let key = cacheKey else { return }
        recentsCache.views[key] = rows.map { CachedEntry(item: $0.item, date: $0.date, groupCount: $0.groupCount) }
        cacheSaveTask?.cancel()
        let snapshot = recentsCache
        cacheSaveTask = Task.detached(priority: .background) {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            CacheStore.save(snapshot)
        }
    }

    func clearCache() {
        cacheSaveTask?.cancel()
        recentsCache = RecentsCache()
        CacheStore.clear()
        cacheClears += 1
    }

    func saveCacheNow() {
        cacheSaveTask?.cancel()
        CacheStore.save(recentsCache.removing(under: deniedLocations))
    }

    func noteFirstRows() {
        guard firstRowsSinceLaunch == nil else { return }
        firstRowsSinceLaunch = Date().timeIntervalSince(BuildInfo.launchedAt)
        diagnostics.firstRowsSinceLaunch = firstRowsSinceLaunch
        let seconds = firstRowsSinceLaunch ?? 0
        let cached = showingCachedRows
        performanceLog.notice("first rows \(seconds, format: .fixed(precision: 3)) s after launch (cached: \(cached))")
    }

    func refilter() {
        if filterTask != nil && filtering { diagnostics.filterRunsCancelled += 1 }
        filterTask?.cancel()
        guard lastRefresh != nil else { return }
        let gen = generation
        if isLoading { loadingMessage = "Filtering and sorting \(rawItems.count.formatted()) items…" }
        filtering = true
        filterSequence += 1
        let sequence = filterSequence
        let input = pipelineInput()
        let kind = input.kind
        let home = self.home
        let order = sortOrder
        let limit = Self.rowLimit

        filterTask = Task.detached(priority: .userInitiated) {
            let started = Date()
            let output = ResultsPipeline.run(input) { Task.isCancelled }
            if Task.isCancelled { return }
            let rows = output.entries.map {
                FileRow(item: $0.item, date: $0.date, home: home, groupCount: $0.groupCount, kindFilter: kind)
            }
            let truncated = rows.count > limit
            let finalRows = ResultPolicy.page(rows, limit: limit) { a, b in
                for comparator in order {
                    let result = comparator.compare(a, b)
                    if result != .orderedSame { return result == .orderedAscending }
                }
                return a.item.path < b.item.path
            }
            if Task.isCancelled { return }
            let seconds = Date().timeIntervalSince(started)
            await MainActor.run {
                guard self.generation == gen, self.filterSequence == sequence else { return }
                self.filtering = false
                self.showingCachedRows = false
                self.rows = finalRows
                self.storeInCache(finalRows)
                self.noteFirstRows()
                self.diagnostics.firstRowsSinceLaunch = self.firstRowsSinceLaunch
                self.hiddenCount = output.stats.hidden
                self.diagnostics.stats = output.stats
                self.diagnostics.lastFilterSeconds = seconds
                self.truncated = truncated
                self.isLoading = false
                if let pending = self.pendingSelection, finalRows.contains(where: { $0.id == pending }) {
                    self.selectedIDs = [pending]
                    self.pendingSelection = nil
                } else {
                    self.selectedIDs.formIntersection(finalRows.map(\.id))
                }
                if self.previewURL.map({ url in !finalRows.contains { $0.id == url } }) ?? false { self.previewURL = nil }
                if self.pendingDataRefilter {
                    self.pendingDataRefilter = false
                    self.refilter()
                }
            }
        }
    }

    /// A snapshot of everything filtering depends on, safe to hand to a background task.
    func pipelineInput() -> PipelineInput {
        let settings = filters.adjusted(for: query, browsing: currentFolder != nil && !isSearching, peek: showEverything)
        let folderScope = sourceIsSpotlightSearch && searchScope == .everywhere ? nil : currentFolder
        let repositories = self.repositories
        let kind = sourceIsSpotlightSearch ? nil : currentRecents
        return PipelineInput(
            items: rawItems, kind: kind, cutoff: filters.timeRange.cutoff(), query: query,
            spotlightMatchedTerms: contentQuery == query, settings: settings,
            context: FilterContext(home: home, root: folderScope) { repositories.isRepositoryRoot($0) },
            collapse: settings.collapseBursts && kind != nil && kind != .opened && !isSearching,
            burstThreshold: Self.burstThreshold)
    }

    /// Describes the current view without names or paths (safe for diagnostics).
    var diagnosticSource: String {
        if usesSpotlightSearch { return searchScope == .everywhere ? "Search · Entire Home" : "Search · Folder" }
        if let kind = currentRecents { return "Recents · \(kind.title) · \(filters.timeRange.title)" }
        return currentFolder == nil ? "None" : "Folder"
    }

    func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            if usesSpotlightSearch || sourceIsSpotlightSearch || filters.searchContents { reload() } else { refilter() }
        }
    }
}
