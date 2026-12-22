import SwiftUI

struct FileInspector: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let selected = model.rows.filter { model.selectedIDs.contains($0.id) }
        if selected.count > 1 {
            Form {
                Section("\(selected.count) items selected") {
                    LabeledContent("Total size", value: ByteCountFormatter.string(
                        fromByteCount: selected.compactMap(\.item.size).reduce(0, +), countStyle: .file))
                    LabeledContent("Folders", value: selected.filter(\.item.isDirectory).count.formatted())
                }
                Button("Reveal in Finder") { model.revealInFinder(selected.map(\.id)) }
            }.formStyle(.grouped)
        } else if let row = selected.first {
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
