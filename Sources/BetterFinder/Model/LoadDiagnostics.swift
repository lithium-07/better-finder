import BetterFinderCore
import Foundation

/// What happened while loading the current view: timing, snapshot ordering and per-stage counts.
/// Contains no file names, paths or search text, so it can be shared in bug reports.
struct LoadDiagnostics: Sendable {
    var source = ""
    var startedAt = Date()
    var firstResultsAfter: TimeInterval?
    /// Time from reload to showing cached rows, when the view had a cache.
    var cachedRowsAfter: TimeInterval?
    /// Time from process launch to the first rows on screen (set once per launch).
    var firstRowsSinceLaunch: TimeInterval?
    var snapshotsReceived = 0
    var lastSnapshot = 0
    var staleSnapshotsDropped = 0
    /// Live updates that only touched hidden files, so the rows were left as they were.
    var invisibleUpdatesSkipped = 0
    var filterRunsCancelled = 0
    var lastCollectSeconds: TimeInterval = 0
    var lastFilterSeconds: TimeInterval = 0
    var stats = PipelineStats()
    var error: String?
}
