import Foundation

/// Everything the results pipeline needs, captured at one moment so it can run off the main thread.
public struct PipelineInput: Sendable {
    public var items: [FileItem]
    /// The Recents view being shown, or nil for folders and Spotlight searches.
    public var kind: RecentsKind?
    public var cutoff: Date?
    public var query: SearchQuery
    /// True when Spotlight already matched the name/content terms (content search).
    public var spotlightMatchedTerms: Bool
    public var settings: FilterSettings
    public var context: FilterContext
    public var collapse: Bool
    public var burstThreshold: Int

    public init(items: [FileItem], kind: RecentsKind?, cutoff: Date?, query: SearchQuery,
                spotlightMatchedTerms: Bool = false, settings: FilterSettings, context: FilterContext,
                collapse: Bool, burstThreshold: Int) {
        self.items = items
        self.kind = kind
        self.cutoff = cutoff
        self.query = query
        self.spotlightMatchedTerms = spotlightMatchedTerms
        self.settings = settings
        self.context = context
        self.collapse = collapse
        self.burstThreshold = burstThreshold
    }
}

/// Counts for each stage, so a missing file can be traced to the stage that dropped it.
/// Every received item lands in exactly one of notInView, outsideWindow, notMatchingSearch, hidden or kept.
public struct PipelineStats: Sendable, Equatable {
    public var received = 0
    /// No date for this view (e.g. never opened, in Opened), or a folder in a files-only view.
    public var notInView = 0
    public var outsideWindow = 0
    public var notMatchingSearch = 0
    public var hidden = 0
    public var hiddenByReason: [FilterReason: Int] = [:]
    public var kept = 0
    /// Rows after burst grouping, and how many of them are groups.
    public var rows = 0
    public var groups = 0

    public init() {}

    /// These counts with `delta`'s added (rows and groups are unchanged by a delta).
    public func applying(_ delta: PipelineStats) -> PipelineStats {
        var result = self
        result.received += delta.received
        result.notInView += delta.notInView
        result.outsideWindow += delta.outsideWindow
        result.notMatchingSearch += delta.notMatchingSearch
        result.hidden += delta.hidden
        for (reason, count) in delta.hiddenByReason {
            let total = result.hiddenByReason[reason, default: 0] + count
            result.hiddenByReason[reason] = total == 0 ? nil : total
        }
        return result
    }
}

public struct PipelineEntry: Sendable {
    public let item: FileItem
    public let date: Date?
    public let groupCount: Int?
}

public struct PipelineOutput: Sendable {
    public var entries: [PipelineEntry]
    public var stats: PipelineStats
}

/// One item that was added (`old` is nil), removed (`new` is nil) or changed between two deliveries
/// of a live query.
public struct ItemChange: Sendable {
    public let old: FileItem?
    public let new: FileItem?
    public init(old: FileItem?, new: FileItem?) {
        self.old = old
        self.new = new
    }
}

/// Where the pipeline puts a single item.
public enum PipelineOutcome: Equatable, Sendable {
    case notInView, outsideWindow, notMatchingSearch
    case hidden(FilterReason)
    case kept(Date?)
}

/// Turns raw Spotlight or folder results into what the window shows. Shared by the app and
/// `--dump`, so diagnostics always describe exactly what users see.
public enum ResultsPipeline {
    public static func run(_ input: PipelineInput, isCancelled: () -> Bool = { false }) -> PipelineOutput {
        var stats = PipelineStats()
        stats.received = input.items.count
        let home = input.context.home
        var kept: [(FileItem, Date?)] = []
        kept.reserveCapacity(input.items.count)
        let applyQuery = !input.query.isEmpty
        let memo = FolderVerdictMemo()

        for (index, item) in input.items.enumerated() {
            if index % 2048 == 0 && isCancelled() { break }
            switch outcome(of: item, input: input, applyQuery: applyQuery, memo: memo) {
            case .notInView: stats.notInView += 1
            case .outsideWindow: stats.outsideWindow += 1
            case .notMatchingSearch: stats.notMatchingSearch += 1
            case .hidden(let reason):
                stats.hidden += 1
                stats.hiddenByReason[reason, default: 0] += 1
            case .kept(let date): kept.append((item, date))
            }
        }
        stats.kept = kept.count

        var entries: [PipelineEntry]
        if input.collapse {
            entries = BurstGrouping.collapse(kept.map { ($0.0, $0.1 ?? .distantPast) }, home: home,
                                             threshold: input.burstThreshold)
                .map { PipelineEntry(item: $0.item, date: $0.date, groupCount: $0.groupCount) }
        } else {
            entries = kept.map { PipelineEntry(item: $0.0, date: $0.1, groupCount: nil) }
        }
        // A real folder and its synthetic group can both appear (Downloaded includes folders).
        // Prefer the group so a URL always identifies just one row.
        let groups = Set(entries.compactMap { $0.groupCount == nil ? nil : $0.item.url })
        if !groups.isEmpty { entries.removeAll { $0.groupCount == nil && groups.contains($0.item.url) } }
        stats.rows = entries.count
        stats.groups = groups.count
        return PipelineOutput(entries: entries, stats: stats)
    }

    /// The stage that keeps or drops `item`. `run` uses this for every item.
    public static func outcome(of item: FileItem, input: PipelineInput, memo: FolderVerdictMemo? = nil) -> PipelineOutcome {
        outcome(of: item, input: input, applyQuery: !input.query.isEmpty, memo: memo)
    }

    private static func outcome(of item: FileItem, input: PipelineInput, applyQuery: Bool,
                                memo: FolderVerdictMemo?) -> PipelineOutcome {
        var date = item.modified
        if let kind = input.kind {
            if item.isBrowsableFolder && !kind.includesFolders { return .notInView }
            guard let relevant = kind.relevantDate(for: item, home: input.context.home) else { return .notInView }
            if let cutoff = input.cutoff, relevant < cutoff { return .outsideWindow }
            date = relevant
        }
        if applyQuery && !input.query.matches(item, spotlightMatchedTerms: input.spotlightMatchedTerms) {
            return .notMatchingSearch
        }
        if let reason = input.settings.rejection(for: item, context: input.context, memo: memo) { return .hidden(reason) }
        return .kept(date)
    }

    /// When applying `changes` to `input.items` cannot change `run`'s rows, returns how its stage
    /// counts change; otherwise nil. Rows are unaffected when no version of any changed item is kept
    /// and changed items keep their paths. Live queries use this to skip re-running the pipeline when
    /// only hidden files changed (apps rewrite caches and settings in ~/Library every few seconds).
    public static func invisibleDelta(_ changes: [ItemChange], input: PipelineInput) -> PipelineStats? {
        let memo = FolderVerdictMemo()
        var delta = PipelineStats()
        for change in changes {
            if let old = change.old, let new = change.new, old.path != new.path { return nil }
            for (item, sign) in [(change.old, -1), (change.new, 1)] {
                guard let item else { continue }
                delta.received += sign
                switch outcome(of: item, input: input, memo: memo) {
                case .kept: return nil
                case .notInView: delta.notInView += sign
                case .outsideWindow: delta.outsideWindow += sign
                case .notMatchingSearch: delta.notMatchingSearch += sign
                case .hidden(let reason):
                    delta.hidden += sign
                    delta.hiddenByReason[reason, default: 0] += sign
                }
            }
        }
        return delta
    }

    public static func changesAreInvisible(_ changes: [ItemChange], input: PipelineInput) -> Bool {
        invisibleDelta(changes, input: input) != nil
    }
}
