import AppKit
import Carbon.HIToolbox

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    /// Carbon modifier flags, which is what the system's hot key API takes.
    var modifiers: UInt32

    static let standard = Shortcut(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(cmdKey | shiftKey))

    static var changed: (Shortcut) -> Void = { _ in }

    static var saved: Shortcut {
        get {
            UserDefaults.standard.data(forKey: "shortcut")
                .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? standard
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "shortcut")
            changed(newValue)
        }
    }
}

extension Shortcut {
    private static let symbols: [(NSEvent.ModifierFlags, Int, String)] = [
        (.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘"),
    ]

    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// Nil unless the event has a modifier that keeps the shortcut from firing during normal typing.
    init?(event: NSEvent) {
        guard !event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        keyCode = UInt32(event.keyCode)
        modifiers = Self.symbols.reduce(0) { event.modifierFlags.contains($1.0) ? $0 | UInt32($1.1) : $0 }
    }

    /// For example ⇧⌘V.
    var label: String {
        let prefix = Self.symbols.filter { modifiers & UInt32($0.1) != 0 }.map(\.2).joined()
        let key = Self.specialKeys[Int(keyCode)] ?? Keyboard.character(for: CGKeyCode(keyCode))?.uppercased() ?? "?"
        return prefix + key
    }
}

/// A system-wide shortcut. Needs no permission, and the key press never reaches the app in front.
final class HotKey {
    var action: () -> Void = {}
    private var registration: EventHotKeyRef?
    private var isHandlerInstalled = false

    func register(_ shortcut: Shortcut) {
        installHandler()
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: 0x434C_4950, id: 1),
            GetApplicationEventTarget(), 0, &registration)
    }

    private func installHandler() {
        guard !isHandlerInstalled else { return }
        isHandlerInstalled = true
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, context in
                // Carbon delivers these on the main thread.
                nonisolated(unsafe) let hotKey = context
                MainActor.assumeIsolated {
                    if let hotKey { Unmanaged<HotKey>.fromOpaque(hotKey).takeUnretainedValue().action() }
                }
                return noErr
            },
            1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
    }
}
