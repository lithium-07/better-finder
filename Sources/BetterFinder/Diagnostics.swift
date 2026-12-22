import BetterFinderCore
import Foundation

/// `BetterFinder --dump <activity|opened|downloaded|edited|created|search:TEXT>` runs the same
/// Spotlight query and filters as the window and prints what it would show, then exits.
enum Diagnostics {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--dump") else { return }
        let target = index + 1 < args.count ? args[index + 1] : "activity"
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let settings = FilterSettings()
        let cutoff = settings.timeRange.cutoff()!

        let kind = RecentsKind(rawValue: target)
        let query = target.hasPrefix("search:") ? SearchQuery(String(target.dropFirst(7))) : nil
        let queryString: String
        if let query {
            queryString = SpotlightQueries.search(query, contents: false)
        } else if let kind {
            queryString = SpotlightQueries.recents(kind, since: cutoff)
        } else {
            print("Unknown target \(target)")
            exit(2)
        }

        let started = Date()
        let done = DispatchSemaphore(value: 0)
        var gathered: [FileItem] = []
        let search = SpotlightSearch(queryString: queryString, scope: home, onFailure: { print($0); exit(1) }) { items in
            gathered = items
            done.signal()
        }
        search.start()
        guard done.wait(timeout: .now() + 60) == .success else { print("Search timed out"); exit(1) }
        search.stop()
        let gatherTime = Date().timeIntervalSince(started)

        let detector = RepositoryDetector()
        let context = FilterContext(home: home) { detector.isRepositoryRoot($0) }
        var shown: [(Date, FileItem)] = []
        var hiddenByCategory: [FileCategory: Int] = [:]
        for item in gathered {
            var date = item.modified
            if let kind {
                if item.isBrowsableFolder && !kind.includesFolders { continue }
                guard let d = kind.relevantDate(for: item, home: home), d >= cutoff else { continue }
                date = d
            }
            if let query, !query.matches(item) { continue }
            if settings.allows(item, context: context) {
                shown.append((date ?? .distantPast, item))
            } else {
                hiddenByCategory[item.category, default: 0] += 1
            }
        }
        shown.sort { $0.0 > $1.0 }
        if let kind, kind != .opened, settings.collapseBursts {
            let grouped = BurstGrouping.collapse(shown.map { ($0.1, $0.0) }, home: home, threshold: AppModel.burstThreshold)
            print("Collapsed busy folders: \(shown.count) files → \(grouped.count) rows "
                + "(\(grouped.filter { $0.groupCount != nil }.count) folder rows)")
            var rowParents: [String: Int] = [:]
            for g in grouped {
                let parts = g.item.url.abbreviatedPath(home: home).split(separator: "/")
                rowParents[parts.prefix(4).joined(separator: "/"), default: 0] += 1
            }
            print("Rows by area: " + rowParents.sorted { $0.value > $1.value }.prefix(10)
                .map { "\($0.key) \($0.value)" }.joined(separator: " | "))
            for g in grouped.filter({ $0.groupCount != nil }).sorted(by: { $0.groupCount! > $1.groupCount! }).prefix(8) {
                print("  [\(g.groupCount!) files] \(g.item.url.abbreviatedPath(home: home))")
            }
        }

        print("Spotlight returned \(gathered.count) items in \(String(format: "%.2f", gatherTime))s")
        print("Shown: \(shown.count)   Hidden by filters: \(hiddenByCategory.values.reduce(0, +))")
        print("Hidden by category: " + hiddenByCategory.sorted { $0.value > $1.value }
            .map { "\($0.key.title) \($0.value)" }.joined(separator: ", "))
        var byFolder: [String: Int] = [:]
        for (_, item) in shown {
            let parts = item.url.abbreviatedPath(home: home).split(separator: "/").prefix(3)
            byFolder[parts.dropLast().joined(separator: "/"), default: 0] += 1
        }
        print("Shown by folder: " + byFolder.sorted { $0.value > $1.value }.prefix(12)
            .map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        for (date, item) in shown.prefix(25) {
            print(String(format: "  %@  %-13@ %@", FileRow.format(date), item.category.kindLabel,
                         item.url.abbreviatedPath(home: home)))
        }
        exit(0)
    }
}
