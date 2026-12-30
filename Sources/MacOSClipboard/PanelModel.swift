import AppKit
import ClipboardCore
import Observation

/// A row in the panel, from either tab.
enum Entry: Identifiable, Equatable {
    case copied(HistoryItem)
    case dictated(Transcript)

    enum ID: Hashable {
        case copied(Int64)
        case dictated(String)
    }

    var id: ID {
        switch self {
        case .copied(let item): .copied(item.id)
        case .dictated(let transcript): .dictated(transcript.id)
        }
    }

    var date: Date {
        switch self {
        case .copied(let item): item.date
        case .dictated(let transcript): transcript.date
        }
    }

    var isPinned: Bool {
        if case .copied(let item) = self { item.isPinned } else { false }
    }
}

@Observable
final class PanelModel {
    enum Tab {
        case clipboard, wispr
    }

    var tab = Tab.clipboard { didSet { if tab != oldValue { reload(keepingSelection: false) } } }
    var query = "" { didSet { if query != oldValue { reload(keepingSelection: false) } } }
    private(set) var entries: [Entry] = []
    private(set) var selection: Entry.ID?
    /// Set when the keyboard moves the selection, so the list scrolls then and not on hover or click.
    private(set) var scrollTarget: Entry.ID?
    private(set) var hasLoaded = false
    private(set) var failed = false
    var canPaste = true
    private(set) var hasWispr = false
    /// While ⌘ is held, rows show the number that pastes them.
    var showsNumbers = false

    @ObservationIgnored var choose: (Entry, _ asPlainText: Bool) -> Void = { _, _ in }
    @ObservationIgnored var close: () -> Void = {}
    @ObservationIgnored var openSettings: () -> Void = {}

    @ObservationIgnored private let history: HistoryStore
    @ObservationIgnored private let wispr: WisprFlow
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private let thumbnails = NSCache<NSNumber, NSImage>()

    init(history: HistoryStore, wispr: WisprFlow) {
        self.history = history
        self.wispr = wispr
        reload(keepingSelection: false)
    }

    // MARK: Loading

    func prepareToOpen() {
        canPaste = Keyboard.canPaste
        hasWispr = wispr.isInstalled
        showsNumbers = false
        tab = .clipboard
        query = ""
        reload(keepingSelection: false)
    }

    func historyChanged() {
        if tab == .clipboard { reload(keepingSelection: true) }
    }

    private func reload(keepingSelection: Bool) {
        loading?.cancel()
        loading = Task { [tab, query] in
            let result: [Entry]?
            do {
                result = switch tab {
                case .clipboard: try await history.items(matching: query).map(Entry.copied)
                case .wispr: try await wispr.transcripts(matching: query).map(Entry.dictated)
                }
            } catch {
                result = nil
            }
            guard !Task.isCancelled else { return }

            failed = result == nil
            entries = result ?? []
            hasLoaded = true
            if !keepingSelection || !entries.contains(where: { $0.id == selection }) {
                // The latest copy, even when pinned items sit above it.
                selection = (entries.first { !$0.isPinned } ?? entries.first)?.id
                scrollTarget = entries.first?.id
            }
        }
    }

    func thumbnail(for item: HistoryItem) async -> NSImage? {
        let key = NSNumber(value: item.id)
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let data = try? await history.thumbnail(id: item.id), let image = NSImage(data: data) else { return nil }
        thumbnails.setObject(image, forKey: key)
        return image
    }

    // MARK: Choosing

    func moveSelection(by offset: Int) {
        guard !entries.isEmpty else { return }
        let current = entries.firstIndex { $0.id == selection } ?? 0
        selection = entries[min(max(current + offset, 0), entries.count - 1)].id
        scrollTarget = selection
    }

    func chooseSelected(asPlainText: Bool = false) {
        guard let entry = selected else { return }
        choose(entry, asPlainText)
    }

    func choose(number: Int) {
        guard entries.indices.contains(number - 1) else { return }
        choose(entries[number - 1], false)
    }

    private var selected: Entry? { entries.first { $0.id == selection } }

    // MARK: Editing

    func togglePinOnSelected() {
        if case .copied(let item) = selected { togglePin(item) }
    }

    func deleteSelected() {
        if case .copied(let item) = selected { delete(item) }
    }

    func togglePin(_ item: HistoryItem) {
        update { try await $0.setPinned(!item.isPinned, id: item.id) }
    }

    func delete(_ item: HistoryItem) {
        if selection == .copied(item.id), let index = entries.firstIndex(where: { $0.id == selection }) {
            entries.remove(at: index)
            selection = entries.isEmpty ? nil : entries[min(index, entries.count - 1)].id
        }
        update { try await $0.delete(id: item.id) }
    }

    func clear() {
        update { try await $0.clear() }
    }

    private func update(_ change: @escaping (HistoryStore) async throws -> Void) {
        Task {
            do { try await change(history) } catch { NSSound.beep() }
            historyChanged()
        }
    }
}
