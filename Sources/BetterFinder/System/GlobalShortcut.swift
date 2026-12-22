import AppKit
import Carbon.HIToolbox

/// The system-wide shortcut that brings BetterFinder forward.
enum HotKeyPreset: String, CaseIterable, Identifiable {
    case controlOptionCommandF, controlOptionSpace, optionCommandB, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .controlOptionCommandF: "⌃⌥⌘F"
        case .controlOptionSpace: "⌃⌥Space"
        case .optionCommandB: "⌥⌘B"
        case .off: "Off"
        }
    }
    var keyAndModifiers: (UInt32, UInt32)? {
        switch self {
        case .controlOptionCommandF: (UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey | controlKey))
        case .controlOptionSpace: (UInt32(kVK_Space), UInt32(optionKey | controlKey))
        case .optionCommandB: (UInt32(kVK_ANSI_B), UInt32(cmdKey | optionKey))
        case .off: nil
        }
    }
    static var saved: HotKeyPreset {
        HotKeyPreset(rawValue: UserDefaults.standard.string(forKey: "hotKey") ?? "") ?? .controlOptionCommandF
    }
}

// Register only the chosen chord. No keyboard monitoring or Accessibility permission.
@MainActor
final class GlobalShortcut {
    static let shared = GlobalShortcut()
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    /// Replaces any registered shortcut with `preset`. Returns false if macOS refused it
    /// (usually because another app already uses that chord).
    func apply(_ preset: HotKeyPreset) -> Bool {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let (key, modifiers) = preset.keyAndModifiers else { return true }
        if handler == nil && !installHandler() { return false }
        return RegisterEventHotKey(key, modifiers, EventHotKeyID(signature: 0x42464E44, id: 1),
                                   GetApplicationEventTarget(), 0, &hotKey) == noErr
    }

    private func installHandler() -> Bool {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var identifier = EventHotKeyID(signature: 0, id: 0)
            guard let event, GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr,
                identifier.signature == 0x42464E44 else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) })?.makeKeyAndOrderFront(nil)
            }
            return noErr
        }, 1, &event, nil, &handler)
        return installed == noErr
    }
}
