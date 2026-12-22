import SwiftUI

struct StatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            if model.isLoading {
                Text("Loading…").foregroundStyle(.secondary)
            }
            if let operation = model.operation {
                ProgressView(value: Double(operation.completed), total: Double(max(operation.total, 1)))
                    .frame(width: 80)
                Text(operation.label).lineLimit(1).truncationMode(.middle)
                Button("Cancel") { model.cancelOperation() }
                    .help("Stops after the current item. Nothing is left half-copied.")
            }
            if model.liveRecents && !model.updating && model.lastRefresh != nil {
                Label("Live", systemImage: "bolt.horizontal.circle")
                    .help("Listening for Spotlight updates. New results appear automatically.")
            }
            if !model.updating, let date = model.lastRefresh {
                Text("Updated " + date.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
            }
            if let error = model.hotkeyError { Text(error) }
            if !model.isLoading { Text(summary).foregroundStyle(.secondary) }
            Spacer()
            if model.showEverything {
                Button("Showing everything · Restore filters") { model.showEverything = false }
                    .buttonStyle(.link)
            } else if model.hiddenCount > 0 {
                Button("\(model.hiddenCount.formatted()) hidden by filters · Show") { model.showEverything = true }
                    .buttonStyle(.link)
                    .help("Temporarily show files hidden by your noise filters")
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private var summary: String {
        let count = model.rows.count
        var text = "\(count.formatted()) item\(count == 1 ? "" : "s")"
        if model.truncated { text += " (first \(AppModel.rowLimit.formatted()) shown)" }
        if !model.selectedIDs.isEmpty { text = "\(model.selectedIDs.count) of " + text + " selected" }
        return text
    }
}
