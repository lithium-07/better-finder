import BetterFinderCore
import Foundation

/// Progress of the running file operation, shown in the status bar with a Cancel button.
struct OperationProgress {
    let kind: FileOperationKind
    var completed = 0
    var total: Int
    var current = ""
    let token = CancellationToken()

    var label: String {
        let verb: String
        switch kind {
        case .copy: verb = "Copying"
        case .move: verb = "Moving"
        case .trash: verb = "Moving to Trash"
        case .duplicate: verb = "Duplicating"
        case .rename: verb = "Renaming"
        case .newFolder: verb = "Creating folder"
        }
        return total > 1 ? "\(verb) \(min(completed + 1, total)) of \(total) — \(current)" : "\(verb) \(current)"
    }
}

/// A destructive operation that needs a yes from the user first.
struct PendingConfirmation {
    let title: String
    let message: String
    let actionTitle: String
    let action: @MainActor () -> Void
}
