import BetterFinderCore
import Foundation

/// Command-line diagnostics. Runs the same Spotlight query and `ResultsPipeline` as the window:
///
///     BetterFinder --dump <activity|opened|downloaded|edited|created|search:TEXT>
///                  [--scope PATH] [--range today|week|month|quarter|year|any] [--paths]
///
/// Prints counts for each stage. `--paths` also lists every row; use it only on fixtures,
/// never in shared bug reports.
enum Diagnostics {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let index = args.firstIndex(of: "--dump") else { return }
        func option(_ name: String) -> String? {
            args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        let target = index + 1 < args.count ? args[index + 1] : "activity"
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let scope = option("--scope").map { URL(fileURLWithPath: $0).standardizedFileURL } ?? home
        let range = option("--range").flatMap(TimeRange.init(rawValue:)) ?? .month
        let listPaths = args.contains("--paths")

        let kind = RecentsKind(rawValue: target)
        let query = target.hasPrefix("search:") ? SearchQuery(String(target.dropFirst(7))) : SearchQuery("")
        let queryString: String
        if !query.isEmpty {
            queryString = SpotlightQueries.search(query, contents: false)
        } else if let kind {
            queryString = SpotlightQueries.recents(kind, since: range.cutoff())
        } else {
            print("Unknown view \(target)")
            exit(2)
        }

        let done = DispatchSemaphore(value: 0)
        var snapshot: SpotlightSnapshot?
        var failure: String?
        let search = SpotlightSearch(queryString: queryString, scope: scope, onFailure: {
            failure = $0
            done.signal()
        }) {
            snapshot = $0
            done.signal()
        }
        search.start()
        if done.wait(timeout: .now() + 120) == .timedOut { failure = "Timed out after 120 s" }
        search.stop()
        guard let snapshot, failure == nil else {
            print("Spotlight failed: \(failure ?? "unknown")")
            exit(1)
        }

        var settings = FilterSettings()
        settings.timeRange = range
        let detector = RepositoryDetector()
        let output = ResultsPipeline.run(PipelineInput(
            items: snapshot.items, kind: query.isEmpty ? kind : nil, cutoff: range.cutoff(), query: query,
            settings: settings, context: FilterContext(home: home) { detector.isRepositoryRoot($0) },
            collapse: settings.collapseBursts && kind != nil && kind != .opened && query.isEmpty,
            burstThreshold: AppModel.burstThreshold))

        let s = output.stats
        print(String(format: "Spotlight: %d items in %.2f s (read %.2f s)", s.received, snapshot.sinceStart,
                     snapshot.collectSeconds))
        print("Stages: not in view \(s.notInView), outside window \(s.outsideWindow), "
            + "not matching search \(s.notMatchingSearch), hidden \(s.hidden), kept \(s.kept)")
        if !s.hiddenByReason.isEmpty {
            print("Hidden by: " + s.hiddenByReason.sorted { $0.value > $1.value }
                .map { "\($0.key.title) \($0.value)" }.joined(separator: ", "))
        }
        print("Rows: \(s.rows) (\(s.groups) collapsed folders)")
        let sorted = output.entries.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        for entry in listPaths ? sorted : Array(sorted.prefix(15)) {
            let group = entry.groupCount.map { " [\($0) files]" } ?? ""
            print("ROW \(FileRow.format(entry.date)) | \(entry.item.category.kindLabel) | "
                + entry.item.url.abbreviatedPath(home: home) + group)
        }
        exit(0)
    }
}
