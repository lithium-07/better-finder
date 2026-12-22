import BetterFinderCore
import SwiftUI

struct NameCell: View {
    let row: FileRow

    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: IconCache.shared.icon(for: row.item))
                .resizable()
                .frame(width: 16, height: 16)
            Text(row.name)
                .lineLimit(1)
                .truncationMode(.middle)
            if let count = row.groupCount {
                Text("\(count.formatted()) files")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    .foregroundStyle(.secondary)
                    .help("A burst of activity in this folder, collapsed into one row")
            }
        }
        .help(row.item.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.groupCount.map { "\(row.name), folder with \($0) recent files" } ?? row.name)
    }
}

struct SecondaryCell: View {
    let text: String
    var truncation: Text.TruncationMode = .tail

    var body: some View {
        Text(text)
            .lineLimit(1)
            .truncationMode(truncation)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
}
