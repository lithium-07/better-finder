import AppKit
import Carbon.HIToolbox

// Register only the chosen chord. No keyboard monitoring or Accessibility permission.
@MainActor
final class GlobalShortcut {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    func register() -> Bool {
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
        guard installed == noErr else { return false }
        return RegisterEventHotKey(UInt32(kVK_ANSI_F), UInt32(cmdKey | optionKey | controlKey),
            EventHotKeyID(signature: 0x42464E44, id: 1), GetApplicationEventTarget(), 0, &hotKey) == noErr
    }
}
