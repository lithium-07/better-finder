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
            var date = item.modified
            if let kind = input.kind {
                if item.isBrowsableFolder && !kind.includesFolders { stats.notInView += 1; continue }
                guard let relevant = kind.relevantDate(for: item, home: home) else { stats.notInView += 1; continue }
                if let cutoff = input.cutoff, relevant < cutoff { stats.outsideWindow += 1; continue }
                date = relevant
            }
            if applyQuery && !input.query.matches(item, spotlightMatchedTerms: input.spotlightMatchedTerms) {
                stats.notMatchingSearch += 1
                continue
            }
            if let reason = input.settings.rejection(for: item, context: input.context, memo: memo) {
                stats.hidden += 1
                stats.hiddenByReason[reason, default: 0] += 1
                continue
            }
            kept.append((item, date))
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
}
