import AppKit
import BetterFinderCore

/// Plain-text report for bug reports. Deliberately excludes file names, paths, search text,
/// source URLs and contents: only counts, timings, states and the build identity.
enum DiagnosticReport {
    @MainActor
    static func text(for model: AppModel) -> String {
        let d = model.diagnostics
        let s = d.stats
        var lines = [
            BuildInfo.summary,
            "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            "View: \(d.source)",
            "Started: \(d.startedAt.formatted(date: .omitted, time: .standard))",
            "First results after: " + (d.firstResultsAfter.map { String(format: "%.2f s", $0) } ?? "—")
                + " · cached rows after: " + (d.cachedRowsAfter.map { String(format: "%.3f s", $0) } ?? "—")
                + " · first rows since launch: " + (d.firstRowsSinceLaunch.map { String(format: "%.2f s", $0) } ?? "—"),
            "Snapshots: \(d.snapshotsReceived) received, last #\(d.lastSnapshot), \(d.staleSnapshotsDropped) stale dropped, \(d.invisibleUpdatesSkipped) hidden-only updates skipped",
            "Filter runs cancelled: \(d.filterRunsCancelled)",
            String(format: "Last read: %.2f s · last filter: %.2f s", d.lastCollectSeconds, d.lastFilterSeconds),
            "Stages: received \(s.received), not in view \(s.notInView), outside window \(s.outsideWindow), "
                + "not matching search \(s.notMatchingSearch), hidden \(s.hidden), kept \(s.kept)",
            "Rows: \(s.rows) (\(s.groups) collapsed folders)\(model.truncated ? ", truncated" : "")",
        ]
        if !s.hiddenByReason.isEmpty {
            lines.append("Hidden by: " + s.hiddenByReason.sorted { $0.key.rawValue < $1.key.rawValue }
                .map { "\($0.key.rawValue) \($0.value)" }.joined(separator: ", "))
        }
        let guarded = ["Downloads", "Documents", "Desktop"].map { model.home.appendingPathComponent($0) }
        lines.append("Access: " + guarded.map { "\($0.lastPathComponent) \(model.accessState(for: $0).rawValue)" }
            .joined(separator: ", ") + ", \(model.favorites.count) favorites")
        lines.append("Error: \(d.error ?? "none")")
        return lines.joined(separator: "\n")
    }
}
