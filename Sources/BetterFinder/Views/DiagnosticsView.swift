import AppKit
import SwiftUI

/// Help › Recents Diagnostics: what the current view did, safe to paste into a bug report.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let report = DiagnosticReport.text(for: model)
        VStack(alignment: .leading, spacing: 10) {
            Text("This report describes the current view without file names, paths or search text.")
                .foregroundStyle(.secondary)
            ScrollView {
                Text(report)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button("Refresh View") { model.reload(preservingRows: true) }
                Spacer()
                Button("Copy Report") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report, forType: .string)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(minWidth: 520, minHeight: 360)
    }
}
