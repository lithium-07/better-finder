import BetterFinderCore
import Foundation

/// Command-line diagnostics. Runs the same Spotlight query and `ResultsPipeline` as the window:
///
///     BetterFinder --dump <activity|opened|downloaded|edited|created|search:TEXT>
///                  [--scope PATH] [--range today|week|month|quarter|year|any] [--paths] [--bench N]
///                  [--watch SECONDS]   (keep the live query open and print every snapshot)
///
/// Prints counts for each stage. `--paths` also lists every row; use it only on fixtures,
/// never in shared bug reports.
enum Diagnostics {
    static func runIfRequested() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--write-sample"), i + 1 < args.count {
            // Used by scripts/recents-fixtures.sh to check Help › Add a Sample Download.
            do {
                print(try AppModel.writeSample(in: URL(fileURLWithPath: args[i + 1])).path)
                exit(0)
            } catch {
                print("Failed: \(error.localizedDescription)")
                exit(1)
            }
        }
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

        if let runs = option("--bench").flatMap(Int.init) {
            bench(runs: runs, queryString: queryString, scope: scope, home: home, kind: query.isEmpty ? kind : nil,
                  query: query, range: range)
            exit(0)
        }

        if let seconds = option("--watch").flatMap(Double.init) {
            watch(seconds: seconds, queryString: queryString, scope: scope, home: home,
                  kind: query.isEmpty ? kind : nil, query: query, range: range)
            exit(0)
        }

        let done = DispatchSemaphore(value: 0)
        var snapshot: SpotlightSnapshot?
        var failure: String?
        let search = SpotlightSearch(queryString: queryString, scopes: SpotlightScopes.resolve(query, in: scope), onFailure: {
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

    /// Keeps the live query open, printing each snapshot's rows with a timestamp (seconds since start).
    private static func watch(seconds: Double, queryString: String, scope: URL, home: URL, kind: RecentsKind?,
                              query: SearchQuery, range: TimeRange) {
        let started = Date()
        var settings = FilterSettings()
        settings.timeRange = range
        let search = SpotlightSearch(queryString: queryString, scopes: SpotlightScopes.resolve(query, in: scope),
                                     onFailure: { print("FAILED \($0)") }) { snapshot in
            let output = ResultsPipeline.run(PipelineInput(
                items: snapshot.items, kind: kind, cutoff: range.cutoff(), query: query, settings: settings,
                context: FilterContext(home: home), collapse: false, burstThreshold: AppModel.burstThreshold))
            let invisible = snapshot.changes.map { ResultsPipeline.changesAreInvisible($0, input: PipelineInput(
                items: [], kind: kind, cutoff: range.cutoff(), query: query, settings: settings,
                context: FilterContext(home: home), collapse: false, burstThreshold: AppModel.burstThreshold)) } ?? false
            print(String(format: "SNAPSHOT %d at %.1f s: %d rows%@", snapshot.sequence,
                         Date().timeIntervalSince(started), output.stats.rows,
                         invisible ? " (hidden-only changes: the app skips this one)" : ""))
            for entry in output.entries { print("ROW " + entry.item.url.abbreviatedPath(home: home)) }
            fflush(stdout)
        }
        search.start()
        Thread.sleep(forTimeInterval: seconds)
        search.stop()
    }

    /// Runs the full query + pipeline `runs` times and reports median and p95 per stage.
    private static func bench(runs: Int, queryString: String, scope: URL, home: URL, kind: RecentsKind?,
                              query: SearchQuery, range: TimeRange) {
        var first: [Double] = [], read: [Double] = [], filter: [Double] = [], total: [Double] = []
        var received = 0, rows = 0
        for _ in 0..<max(1, runs) {
            let started = Date()
            let done = DispatchSemaphore(value: 0)
            var snapshot: SpotlightSnapshot?
            let scopes = SpotlightScopes.resolve(query, in: scope)
            let search = SpotlightSearch(queryString: queryString, scopes: scopes, onFailure: { _ in done.signal() }) {
                if snapshot == nil { snapshot = $0; done.signal() }
            }
            search.start()
            _ = done.wait(timeout: .now() + 120)
            search.stop()
            guard let snapshot else { print("Spotlight failed"); return }
            let filterStarted = Date()
            var settings = FilterSettings()
            settings.timeRange = range
            let detector = RepositoryDetector()
            let output = ResultsPipeline.run(PipelineInput(
                items: snapshot.items, kind: kind, cutoff: range.cutoff(), query: query, settings: settings,
                context: FilterContext(home: home) { detector.isRepositoryRoot($0) },
                collapse: kind != nil && kind != .opened && query.isEmpty, burstThreshold: AppModel.burstThreshold))
            filter.append(Date().timeIntervalSince(filterStarted))
            first.append(snapshot.sinceStart)
            read.append(snapshot.collectSeconds)
            total.append(Date().timeIntervalSince(started))
            received = output.stats.received
            rows = output.stats.rows
        }
        func stat(_ name: String, _ values: [Double]) {
            let v = values.sorted()
            let median = v[v.count / 2]
            let p95 = v[min(v.count - 1, Int((Double(v.count) * 0.95).rounded(.up)) - 1)]
            print(String(format: "%-22@ median %7.0f ms   p95 %7.0f ms", name as NSString, median * 1000, p95 * 1000))
        }
        print("\(runs) runs · \(received) Spotlight items → \(rows) rows · \(ProcessInfo.processInfo.machineDescription)")
        stat("Spotlight first results", first)
        stat("  of which reading", read)
        stat("Filter, group, sort", filter)
        stat("Total", total)
        print(String(format: "Resident memory: %.0f MB", Double(ProcessInfo.processInfo.residentBytes) / 1_048_576))
    }
}

extension ProcessInfo {
    var residentBytes: UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }

    var machineDescription: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return "\(String(cString: buffer)), \(processorCount) cores, \(physicalMemory / 1_073_741_824) GB, "
            + "macOS \(operatingSystemVersion.majorVersion).\(operatingSystemVersion.minorVersion)"
    }
}
