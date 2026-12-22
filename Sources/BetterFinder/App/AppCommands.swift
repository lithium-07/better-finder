import AppKit
import SwiftUI

struct AppCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    /// The browser window (not Settings or Diagnostics) is frontmost.
    @MainActor static var mainWindowIsKey: Bool {
        NSApp.keyWindow?.frameAutosaveName == BetterFinderApp.mainWindowAutosaveName
    }

    var body: some Commands {
        // Like Finder and Safari: ⌘W closes the current tab (or the window when it has one tab), and
        // ⌘⇧W closes the window. ⌘⌥W stays free for the system's Close All.
        // The standard About panel shows CFBundleShortVersionString, which drops "-beta.1".
        CommandGroup(replacing: .appInfo) {
            Button("About BetterFinder") {
                NSApp.orderFrontStandardAboutPanel(options: [
                    .applicationVersion: BuildInfo.version,
                    .version: "\(BuildInfo.build), \(BuildInfo.commit)",
                ])
            }
        }
        CommandGroup(replacing: .saveItem) {
            Button(model.tabs.count > 1 && Self.mainWindowIsKey ? "Close Tab" : "Close") {
                if model.tabs.count > 1 && Self.mainWindowIsKey {
                    model.closeTab()
                } else {
                    NSApp.keyWindow?.performClose(nil)
                }
            }
            .keyboardShortcut("w")
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: [.command, .shift])
        }
        CommandGroup(after: .newItem) {
            Button("New Tab") { model.newTab() }.keyboardShortcut("t")
            Button("Save Search") { model.saveSearch() }.keyboardShortcut("s").disabled(!model.isSearching)
            Button("Toggle Inspector") { model.inspectorVisible.toggle() }.keyboardShortcut("i")
            Button("Refresh") { model.reload(preservingRows: true) }.keyboardShortcut("r", modifiers: [.command, .shift])
            Button("New Folder") { model.newFolder() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model.currentFolder == nil)
            Divider()
            Button("Open") { model.openSelection() }
                .keyboardShortcut("o")
            Button("Quick Look") { model.toggleQuickLook() }
                .keyboardShortcut("y")
            Button("Show in Enclosing Folder") {
                if let url = model.selectedURLs.first { model.showInEnclosingFolder(url) }
            }
            .keyboardShortcut("r")
            Button("Reveal in Finder") { model.revealInFinder(model.selectedURLs) }
                .keyboardShortcut("r", modifiers: [.command, .option])
            Divider()
            Button("Rename…") { model.beginRename() }
            Button("Duplicate") { model.duplicate(model.selectedURLs) }
                .keyboardShortcut("d")
            Button("Copy Path") { model.copyPaths(model.selectedURLs) }
                .keyboardShortcut("c", modifiers: [.command, .option])
        }

        CommandMenu("Go") {
            Button("Back") { model.goBack() }
                .keyboardShortcut("[")
                .disabled(model.backStack.isEmpty)
            Button("Forward") { model.goForward() }
                .keyboardShortcut("]")
                .disabled(model.forwardStack.isEmpty)
            Button("Enclosing Folder") { model.goToEnclosingFolder() }
                .keyboardShortcut(.upArrow)
                .disabled(model.currentFolder == nil)
            Divider()
            Button("Recent Activity") { model.selection = .recents(.activity) }
                .keyboardShortcut("1")
            Button("Recently Opened") { model.selection = .recents(.opened) }
                .keyboardShortcut("2")
            Button("Recently Downloaded") { model.selection = .recents(.downloaded) }
                .keyboardShortcut("3")
            Divider()
            Button("Home") { model.selection = .folder(model.home) }
                .keyboardShortcut("h", modifiers: [.command, .shift])
            Button("Desktop") { model.selection = .folder(model.home.appendingPathComponent("Desktop")) }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            Button("Documents") { model.selection = .folder(model.home.appendingPathComponent("Documents")) }
                .keyboardShortcut("o", modifiers: [.command, .shift])
            Button("Downloads") { model.selection = .folder(model.home.appendingPathComponent("Downloads")) }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
    
        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts") {
                NSWorkspace.shared.open(URL(string: "https://github.com/lithium-07/better-finder/blob/main/docs/shortcuts.md")!)
            }
            Button("Add a Sample Download") { model.addSampleDownload() }
            Button("Recents Diagnostics") { openWindow(id: "diagnostics") }
            Button("Folder Access…") {
                openSettings()
            }
        }
    }
}
