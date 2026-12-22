import Foundation

public enum FileOperationKind: String, Sendable {
    case copy, move, trash, duplicate, rename, newFolder

    public var verb: String {
        switch self {
        case .copy: "Copy"
        case .move: "Move"
        case .trash: "Move to Trash"
        case .duplicate: "Duplicate"
        case .rename: "Rename"
        case .newFolder: "New Folder"
        }
    }
}

public enum ItemOutcome: Equatable, Sendable {
    case done
    case failed(String)
    case cancelled
}

public struct ItemResult: Sendable {
    public let source: URL
    public let destination: URL?
    public let outcome: ItemOutcome
}

/// Reverses a completed operation. Each pair moves `current` back to `original`; for copies and
/// duplicates `original` is nil and the copy goes to the Trash (never deleted outright).
public struct UndoRecord: Sendable {
    public let kind: FileOperationKind
    public let pairs: [(current: URL, original: URL?)]

    public var title: String { "Undo \(kind.verb)" }
}

public struct OperationReport: Sendable {
    public var results: [ItemResult] = []
    public var undo: UndoRecord?

    public var done: [ItemResult] { results.filter { $0.outcome == .done } }
    public var failed: [ItemResult] { results.filter { if case .failed = $0.outcome { true } else { false } } }
    public var cancelled: Bool { results.contains { $0.outcome == .cancelled } }
}

/// Problems found before anything is changed.
public enum PreflightIssue: Equatable, Sendable {
    case sourcesMissing(Int)
    case destinationMissing
    case destinationNotWritable
    case destinationInsideSource
    case insufficientSpace(needed: Int64, available: Int64)

    public var message: String {
        switch self {
        case .sourcesMissing(let n):
            "\(n) of the selected items no longer exist. They may have been moved or deleted."
        case .destinationMissing: "The destination folder is no longer available."
        case .destinationNotWritable: "You don’t have permission to add items to the destination."
        case .destinationInsideSource: "A folder can’t be moved or copied into itself."
        case .insufficientSpace(let needed, let available):
            "Not enough space: \(ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)) needed, "
                + "\(ByteCountFormatter.string(fromByteCount: available, countStyle: .file)) available."
        }
    }
}

public final class CancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    public init() {}
    public func cancel() { lock.lock(); flag = true; lock.unlock() }
    public var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return flag }
}

/// Performs file operations safely:
/// - never overwrites: name clashes get " 2", " 3"…; undo refuses to replace something new
/// - copies are written under a hidden temporary name and renamed into place only when complete,
///   so a failed or cancelled copy never leaves a partial file behind
/// - moves across volumes copy first and remove the original only after the copy succeeds
/// - each item gets its own outcome; one failure does not stop the others
/// - cancellation takes effect between items
public struct FileOperationEngine: Sendable {
    public typealias Progress = (_ completed: Int, _ total: Int, _ current: String) -> Void

    private let trashItem: @Sendable (URL) throws -> URL

    /// `trash` moves an item to the Trash and returns where it went (injectable for tests).
    public init(trash: @escaping @Sendable (URL) throws -> URL = FileOperationEngine.systemTrash) {
        trashItem = trash
    }

    public static func systemTrash(_ url: URL) throws -> URL {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        return (result as URL?) ?? url
    }

    // MARK: Preflight

    public func preflight(_ kind: FileOperationKind, _ sources: [URL], to destination: URL?,
                          available: (URL) -> Int64? = FileOperationEngine.availableCapacity) -> PreflightIssue? {
        let fm = FileManager.default
        let missing = sources.filter { !fm.fileExists(atPath: $0.path) }.count
        if missing > 0 { return .sourcesMissing(missing) }
        guard kind == .copy || kind == .move, let destination else { return nil }
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .destinationMissing
        }
        guard fm.isWritableFile(atPath: destination.path) else { return .destinationNotWritable }
        if sources.contains(where: { destination.isInside($0) }) { return .destinationInsideSource }
        let needed = sources.filter { kind == .copy || !sameVolume($0, destination) }.reduce(Int64(0)) { $0 + size(of: $1) }
        if needed > 0, let free = available(destination), free < needed {
            return .insufficientSpace(needed: needed, available: free)
        }
        return nil
    }

    public static func availableCapacity(_ url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? values?.volumeAvailableCapacity.map(Int64.init)
    }

    // MARK: Running

    public func run(_ kind: FileOperationKind, _ sources: [URL], to destination: URL?,
                    cancel: CancellationToken = CancellationToken(), progress: Progress? = nil) -> OperationReport {
        var report = OperationReport()
        var pairs: [(current: URL, original: URL?)] = []
        for (index, source) in sources.enumerated() {
            if cancel.isCancelled {
                report.results.append(ItemResult(source: source, destination: nil, outcome: .cancelled))
                continue
            }
            progress?(index, sources.count, source.lastPathComponent)
            do {
                let result = try perform(kind, source, destination)
                report.results.append(ItemResult(source: source, destination: result, outcome: .done))
                switch kind {
                case .copy, .duplicate, .newFolder: pairs.append((result, nil))
                case .move, .trash, .rename: pairs.append((result, source))
                }
            } catch {
                report.results.append(ItemResult(source: source, destination: nil,
                                                 outcome: .failed(error.localizedDescription)))
            }
            progress?(index + 1, sources.count, source.lastPathComponent)
        }
        if !pairs.isEmpty { report.undo = UndoRecord(kind: kind, pairs: pairs) }
        return report
    }

    public func rename(_ source: URL, to newName: String) -> OperationReport {
        var report = OperationReport()
        let destination = source.deletingLastPathComponent().appendingPathComponent(newName)
        do {
            guard !newName.isEmpty, !newName.contains("/") else { throw CocoaError(.fileWriteInvalidFileName) }
            // Case-only renames point at the same file on case-insensitive volumes.
            let caseOnly = destination.path.lowercased() == source.path.lowercased()
            if !caseOnly && FileManager.default.fileExists(atPath: destination.path) {
                throw CocoaError(.fileWriteFileExists)
            }
            try FileManager.default.moveItem(at: source, to: destination)
            report.results = [ItemResult(source: source, destination: destination, outcome: .done)]
            report.undo = UndoRecord(kind: .rename, pairs: [(destination, source)])
        } catch {
            report.results = [ItemResult(source: source, destination: nil, outcome: .failed(error.localizedDescription))]
        }
        return report
    }

    /// Reverses `record`, item by item. Refuses to overwrite anything now at an original path.
    public func undo(_ record: UndoRecord) -> OperationReport {
        var report = OperationReport()
        for (current, original) in record.pairs.reversed() {
            do {
                if let original {
                    if FileManager.default.fileExists(atPath: original.path) { throw CocoaError(.fileWriteFileExists) }
                    try FileManager.default.createDirectory(at: original.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)
                    try FileManager.default.moveItem(at: current, to: original)
                    report.results.append(ItemResult(source: current, destination: original, outcome: .done))
                } else {
                    let trashed = try trashItem(current)
                    report.results.append(ItemResult(source: current, destination: trashed, outcome: .done))
                }
            } catch {
                report.results.append(ItemResult(source: current, destination: nil, outcome: .failed(error.localizedDescription)))
            }
        }
        return report
    }

    // MARK: Steps

    private func perform(_ kind: FileOperationKind, _ source: URL, _ destination: URL?) throws -> URL {
        switch kind {
        case .trash:
            return try trashItem(source)
        case .duplicate:
            let target = FileNaming.unique(source.lastPathComponent, in: source.deletingLastPathComponent(), suffix: " copy")
            try atomicCopy(source, to: target)
            return target
        case .copy, .move:
            guard let destination else { throw CocoaError(.fileNoSuchFile) }
            if destination.isInside(source) { throw CocoaError(.fileWriteInvalidFileName) }
            let target = FileNaming.unique(source.lastPathComponent, in: destination)
            if kind == .copy {
                try atomicCopy(source, to: target)
            } else if sameVolume(source, destination) {
                try FileManager.default.moveItem(at: source, to: target)  // a rename: atomic
            } else {
                try atomicCopy(source, to: target)
                try FileManager.default.removeItem(at: source)
            }
            return target
        case .newFolder:
            // `source` is the parent folder.
            let target = FileNaming.unique("untitled folder", in: source)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            return target
        case .rename:
            throw CocoaError(.featureUnsupported)  // use rename(_:to:)
        }
    }

    /// Copies to a hidden temporary sibling, then renames into place.
    private func atomicCopy(_ source: URL, to target: URL) throws {
        let temporary = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).bf-partial-\(UUID().uuidString.prefix(8))")
        do {
            try FileManager.default.copyItem(at: source, to: temporary)
            try FileManager.default.moveItem(at: temporary, to: target)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
    }

    private func sameVolume(_ a: URL, _ b: URL) -> Bool {
        let key: Set<URLResourceKey> = [.volumeIdentifierKey]
        guard let va = try? a.resourceValues(forKeys: key).volumeIdentifier,
              let vb = try? b.resourceValues(forKeys: key).volumeIdentifier else { return false }
        return va.isEqual(vb)
    }

    private func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isDirectory != true {
            return Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
        while let child = enumerator?.nextObject() as? URL {
            let v = try? child.resourceValues(forKeys: keys)
            total += Int64(v?.totalFileAllocatedSize ?? v?.fileSize ?? 0)
        }
        return total
    }
}
