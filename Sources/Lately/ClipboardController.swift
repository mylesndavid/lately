import AppKit
import LatelyCore
import os

/// Connects the shortcut, the clipboard, the history and the panel.
final class ClipboardController {
    private let history: HistoryStore
    private let model: PanelModel
    private let panel: ClipboardPanel
    private let monitor: ClipboardMonitor
    private let hotKey = HotKey()
    private var performing: Task<Void, Never>?
    private let log = Logger(subsystem: "lately", category: "history")

    init(history: HistoryStore, openSettings: @escaping () -> Void) {
        self.history = history
        model = PanelModel(history: history, wispr: WisprFlow())
        panel = ClipboardPanel(model: model)
        monitor = ClipboardMonitor()

        model.perform = { [weak self] action, entry in self?.perform(action, on: entry) }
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
            performing?.cancel()
            model.prepareToOpen()
            panel.open(at: InsertionPoint.current())
        }
    }

    private func perform(_ action: Action, on entry: Entry) {
        let pastes = action.pastes && Keyboard.canPaste
        performing?.cancel()
        performing = Task {
            // Only noticeable for a screenshot that iCloud has to download first.
            let spinner = Task {
                try await Task.sleep(for: .milliseconds(150))
                model.feedback = .init(entry: entry.id, stage: .preparing)
            }
            defer { spinner.cancel() }
            do {
                guard let clip = try await clip(for: entry), !Task.isCancelled, panel.isVisible else { return }
                clip.write(to: .general, asPlainText: action.asPlainText)
                monitor.ignoreCurrentContents()
                spinner.cancel()

                if pastes {
                    panel.close()
                    // Gives the text field underneath a moment to get the keyboard back.
                    try? await Task.sleep(for: .milliseconds(30))
                    Keyboard.pressPaste()
                } else {
                    model.feedback = .init(entry: entry.id, stage: .copied)
                }
                try await remember(clip, from: entry)
                if !pastes { await closeAfterFeedback() }
            } catch {
                log.error("Couldn’t copy: \(error)")
                model.feedback = nil
                NSSound.beep()
            }
        }
    }

    private func clip(for entry: Entry) async throws -> Clip? {
        switch entry {
        case .copied(let item): try await history.clip(id: item.id)
        case .captured(let screenshot): try await model.screenshots.clip(of: screenshot)
        case .dictated(let transcript): Clip(text: transcript.text)
        }
    }

    private func remember(_ clip: Clip, from entry: Entry) async throws {
        switch entry {
        case .copied(let item): try await history.touch(id: item.id)
        case .captured: try await history.add(clip, source: Screenshots.bundleIdentifier)
        case .dictated: try await history.add(clip, source: WisprFlow.bundleIdentifier)
        }
    }

    /// Stays just long enough to be read, unless the panel was closed or reopened in the meantime.
    private func closeAfterFeedback() async {
        let shown = model.feedback
        try? await Task.sleep(for: .milliseconds(600))
        if shown != nil, model.feedback == shown { panel.close() }
    }
}
