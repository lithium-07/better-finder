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
                if model.accessOnboarded {
                    FolderAccessList()
                } else {
                    Text("BetterFinder hasn’t asked for access yet.")
                    Button("Request Access…") { model.completeAccessOnboarding() }
                }
            } header: {
                Text("Folders")
            } footer: {
                Text("""
                    macOS asks once per folder. If you said no, allow BetterFinder under Privacy & Security › \
                    Files and Folders, then click Check Again. Files in folders that aren’t allowed are hidden.
                    """)
                .foregroundStyle(.secondary)
            }
            HStack {
                Button("Check Again") { model.refreshAccess(thenReload: true) }
                    .disabled(!model.accessOnboarded)
                Button("Add Folder…") { model.addAccessLocation() }
            }
        }
        .formStyle(.grouped)
    }
}

/// First-run explanation shown before macOS asks for each folder.
struct AccessOnboardingSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Let BetterFinder see your files", systemImage: "folder.badge.questionmark")
                .font(.title2.bold())
            Text("""
                To show recent downloads and browse your folders, BetterFinder needs to read Downloads, \
                Documents and Desktop. macOS will ask once for each folder. BetterFinder only reads file \
                names and dates, works offline and never uploads anything.
                """)
            .fixedSize(horizontal: false, vertical: true)
            Text("You can change this later in Settings › Folder Access.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Not Now") { model.showAccessOnboarding = false }
                Spacer()
                Button("Continue") { model.completeAccessOnboarding() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
