import SwiftUI

struct FileInspector: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let row = model.rows.first(where: { model.selectedIDs.contains($0.id) }) {
            Form {
                Section("File") {
                    Text(row.name).font(.headline)
                    Text(row.item.path).textSelection(.enabled)
                    LabeledContent("Kind", value: row.kind)
                    LabeledContent("Size", value: row.sizeText)
                }
                Section("Activity") {
                    LabeledContent("Opened", value: FileRow.format(row.item.lastOpened))
                    LabeledContent("Added", value: FileRow.format(row.item.added))
                    LabeledContent("Downloaded", value: FileRow.format(row.item.downloaded))
                    LabeledContent("Created", value: FileRow.format(row.item.created))
                    LabeledContent("Modified", value: FileRow.format(row.item.modified))
                    if let source = row.item.whereFrom, let host = URL(string: source)?.host {
                        LabeledContent("Source", value: host)
                    }
                }
                Button("Reveal in Finder") { model.revealInFinder([row.id]) }
            }.formStyle(.grouped)
        } else { Text("Select a file to inspect").foregroundStyle(.secondary) }
    }
}
