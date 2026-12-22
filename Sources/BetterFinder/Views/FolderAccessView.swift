import SwiftUI

/// Lists guarded folders with their access state and what to do about each.
struct FolderAccessList: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(model.accessLocations, id: \.self) { url in
            let state = model.accessState(for: url)
            HStack {
                Image(systemName: state.symbol)
                    .foregroundStyle(state == .granted ? Color.green : state == .denied ? Color.orange : Color.secondary)
                    .accessibilityHidden(true)
                Text(model.displayName(for: url))
                Spacer()
                Text(state.title).foregroundStyle(.secondary)
                if state == .denied {
                    Button("Open System Settings") { FolderAccess.openPrivacySettings() }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct FolderAccessSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                FolderAccessList()
            } header: {
                Text("Folders")
            } footer: {
                Text("""
                    macOS asks once per folder. If you said no, allow BetterFinder under Privacy & Security › \
                    Files and Folders, then click Check Again. If it already shows as allowed there, turn it off \
                    and on again. Files in folders that aren’t allowed are hidden.
                    """)
                .foregroundStyle(.secondary)
            }
            HStack {
                Button("Check Again") { model.refreshAccess(thenReload: true) }
                Button("Add Folder…") { model.addAccessLocation() }
            }
        }
        .formStyle(.grouped)
    }
}
