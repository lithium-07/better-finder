import AppKit
import BetterFinderCore

extension AppModel {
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

    func startSpotlight(_ queryString: String, scope: URL, gen: Int) {
        let search = SpotlightSearch(queryString: queryString, scope: scope, onFailure: { [weak self] message in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
                self.timeoutTask?.cancel()
                self.searchError = message
                self.isLoading = false
            }
        }) { [weak self] items in
            Task { @MainActor in
                guard let self, self.generation == gen else { return }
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
            self.searchError = "Spotlight is taking longer than expected. Check indexing and access, or retry."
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
        if isLoading { loadingMessage = "Filtering and sorting \(items.count.formatted()) items…" }
        filterSequence += 1
        let sequence = filterSequence
        let settings = filters.adjusted(for: query, browsing: currentFolder != nil && !isSearching, peek: showEverything)
        let matched = contentQuery == self.query
        let folderScope = sourceIsSpotlightSearch && searchScope == .everywhere ? nil : currentFolder
        let query = self.query
        let applyQuery = isSearching
        let home = self.home
        let repositories = self.repositories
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

    func scheduleSearch() {
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            if usesSpotlightSearch || sourceIsSpotlightSearch || filters.searchContents { reload() } else { refilter() }
        }
    }
}
