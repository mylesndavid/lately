import AppKit
import ClipboardCore
import os

/// Connects the shortcut, the clipboard, the history and the panel.
final class ClipboardController {
    private let history: HistoryStore
    private let model: PanelModel
    private let panel: ClipboardPanel
    private let monitor: ClipboardMonitor
    private let hotKey = HotKey()
    private let log = Logger(subsystem: "macos-clipboard", category: "history")

    init(history: HistoryStore, openSettings: @escaping () -> Void) {
        self.history = history
        model = PanelModel(history: history, wispr: WisprFlow())
        panel = ClipboardPanel(model: model)
        monitor = ClipboardMonitor()

        model.choose = { [weak self] in self?.paste($0, asPlainText: $1) }
        model.close = { [weak self] in self?.panel.close() }
        model.openSettings = { [weak self] in
            self?.panel.close()
            openSettings()
        }

        monitor.start { [model, log] clip, source in
            do {
                try await history.add(clip, source: source)
                model.historyChanged()
            } catch {
                log.error("Couldn’t save a copy: \(error)")
            }
        }

        hotKey.action = { [weak self] in self?.toggle() }
        hotKey.register(Shortcut.saved)
        Shortcut.changed = { [hotKey] in hotKey.register($0) }
    }

    func toggle() {
        if panel.isVisible {
            panel.close()
        } else {
            model.prepareToOpen()
            panel.open(at: InsertionPoint.current())
        }
    }

    private func paste(_ entry: Entry, asPlainText: Bool) {
        panel.close()
        Task {
            do {
                switch entry {
                case .copied(let item):
                    guard let clip = try await history.clip(id: item.id) else { return }
                    clip.write(to: .general, asPlainText: asPlainText)
                    monitor.ignoreCurrentContents()
                    try await history.touch(id: item.id)
                case .dictated(let transcript):
                    let clip = Clip(text: transcript.text)
                    clip.write(to: .general)
                    monitor.ignoreCurrentContents()
                    try await history.add(clip, source: WisprFlow.bundleIdentifier)
                }
            } catch {
                log.error("Couldn’t paste: \(error)")
                NSSound.beep()
                return
            }
            Keyboard.pressPaste()
        }
    }
}
