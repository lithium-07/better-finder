import SwiftUI

struct WorkspaceBar: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if model.tabs.count > 1 {
                ScrollView(.horizontal) {
                    HStack {
                        let labels = model.tabLabels
                        ForEach(model.tabs.indices, id: \.self) { i in
                            Button(labels[i]) { model.switchTab(i) }
                                .help(model.tabDetail(i))
                                .buttonStyle(.bordered)
                                .tint(i == model.activeTab ? Color.accentColor : Color.secondary)
                        }
                        Button { model.closeTab() } label: { Image(systemName: "xmark") }.help("Close current tab")
                    }
                }
            }
            if let folder = model.currentFolder {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Array(folder.pathComponents.enumerated()), id: \.offset) { index, component in
                            if index > 0 { Image(systemName: "chevron.right").foregroundStyle(.secondary) }
                            Button(component) {
                                let path = NSString.path(withComponents: Array(folder.pathComponents.prefix(index + 1)))
                                model.selection = .folder(URL(fileURLWithPath: path, isDirectory: true))
                            }.buttonStyle(.link)
                        }
                    }
                }
            }
        }.padding(.horizontal, 10)
    }
}
