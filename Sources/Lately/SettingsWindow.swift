import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// A closed window would keep its view alive, checking the permission every second.
    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
        window.title = "Lately"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}

private struct SettingsView: View {
    @AppStorage(Preferences.copiesOnly) private var copiesOnly = false
    @State private var canPaste = Keyboard.canPaste
    @State private var getsScreenshotsInstantly = !Preferences.showsFloatingPreview
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            LabeledContent("Open Lately") { ShortcutRecorder() }
            Picker("Choosing an item", selection: $copiesOnly) {
                Text("Pastes it").tag(false)
                Text("Copies it").tag(true)
            }
            LabeledContent("Paste into other apps") {
                if canPaste {
                    Text("On")
                } else {
                    Button("Turn On…") { Keyboard.requestPastePermission() }
                }
            }
            Toggle(isOn: $getsScreenshotsInstantly) {
                Text("Get screenshots instantly")
                Text("Turns off the floating preview in the corner")
            }
            Toggle("Open at login", isOn: $opensAtLogin)
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .fixedSize()
        .onChange(of: getsScreenshotsInstantly) { _, isOn in Preferences.showsFloatingPreview = !isOn }
        .onChange(of: opensAtLogin) { _, isOn in setOpensAtLogin(isOn) }
        .task {
            // The switch is in System Settings, which doesn't tell us when it is flipped.
            while !Task.isCancelled {
                canPaste = Keyboard.canPaste
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func setOpensAtLogin(_ isOn: Bool) {
        let service = SMAppService.mainApp
        guard isOn != (service.status == .enabled) else { return }
        do {
            try isOn ? service.register() : service.unregister()
        } catch {
            NSSound.beep()
            opensAtLogin = service.status == .enabled
        }
    }
}

private struct ShortcutRecorder: View {
    @State private var shortcut = Shortcut.saved
    @State private var listener: Any?

    var body: some View {
        Button(listener == nil ? shortcut.label : "Press keys…") {
            listener == nil ? start() : stop()
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        listener = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stop()
            } else if let recorded = Shortcut(event: event) {
                shortcut = recorded
                Shortcut.saved = recorded
                stop()
            }
            return nil
        }
    }

    private func stop() {
        if let listener { NSEvent.removeMonitor(listener) }
        listener = nil
    }
}
