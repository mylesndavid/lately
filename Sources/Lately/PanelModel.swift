import AppKit
import LatelyCore
import Observation

/// Something in the panel, from any tab.
enum Entry: Identifiable, Equatable {
    case copied(HistoryItem)
    case captured(Screenshot)
    case dictated(Transcript)

    enum ID: Hashable {
        case copied(Int64)
        case captured(URL)
        case dictated(String)
    }

    var id: ID {
        switch self {
        case .copied(let item): .copied(item.id)
        case .captured(let screenshot): .captured(screenshot.id)
        case .dictated(let transcript): .dictated(transcript.id)
        }
    }

    var date: Date {
        switch self {
        case .copied(let item): item.date
        case .captured(let screenshot): screenshot.date
        case .dictated(let transcript): transcript.date
        }
    }

    var hasThumbnail: Bool {
        switch self {
        case .copied(let item): item.kind == .image
        case .captured: true
        case .dictated: false
        }
    }

    var isPinned: Bool {
        if case .copied(let item) = self { item.isPinned } else { false }
    }
}

struct Action: Equatable {
    /// Otherwise the item is only put on the clipboard.
    var pastes: Bool
    var asPlainText = false
}

struct Feedback: Equatable {
    enum Stage { case preparing, copied }

    let entry: Entry.ID
    let stage: Stage
}

@Observable
final class PanelModel {
    enum Tab {
        case clipboard, screenshots, wispr
    }

    var tab = Tab.clipboard { didSet { if tab != oldValue { reload(keepingSelection: false) } } }
    var query = "" { didSet { if query != oldValue { reload(keepingSelection: false) } } }
    /// The tab that `entries` belong to. Follows `tab` once its entries are ready, so the two change together.
    private(set) var shownTab = Tab.clipboard
    private(set) var entries: [Entry] = []
    private(set) var selection: Entry.ID?
    /// Set when the keyboard moves the selection, so the list scrolls then and not on hover or click.
    private(set) var scrollTarget: Entry.ID?
    private(set) var hasLoaded = false
    private(set) var failed = false
    private(set) var tabs: [Tab] = [.clipboard, .screenshots]
    private(set) var copiesOnly = false
    var canPaste = true
    /// What the chosen entry shows in place of its buttons.
    var feedback: Feedback?
    /// While ⌘ is held, entries show the number that chooses them.
    var showsNumbers = false

    @ObservationIgnored var perform: (Action, Entry) -> Void = { _, _ in }
    @ObservationIgnored var close: () -> Void = {}
    @ObservationIgnored var openSettings: () -> Void = {}

    @ObservationIgnored private let history: HistoryStore
    @ObservationIgnored private let wispr: WisprFlow
    @ObservationIgnored private let findScreenshots: () -> Screenshots
    @ObservationIgnored private var screenshots: Screenshots
    @ObservationIgnored private var screenshotFolder: FolderWatcher?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var mouse = NSEvent.mouseLocation
    @ObservationIgnored private let thumbnails = NSCache<NSString, NSImage>()

    init(
        history: HistoryStore, wispr: WisprFlow,
        screenshots: @escaping @autoclosure () -> Screenshots = Screenshots()
    ) {
        self.history = history
        self.wispr = wispr
        findScreenshots = screenshots
        self.screenshots = screenshots()
        reload(keepingSelection: false)
    }

    // MARK: Loading

    func prepareToOpen() {
        canPaste = Keyboard.canPaste
        copiesOnly = UserDefaults.standard.bool(forKey: Preferences.copiesOnly)
        tabs = wispr.isInstalled ? [.clipboard, .screenshots, .wispr] : [.clipboard, .screenshots]
        screenshots = findScreenshots()
        showsNumbers = false
        feedback = nil
        mouse = NSEvent.mouseLocation
        tab = .clipboard
        query = ""
        reload(keepingSelection: false)
    }

    func historyChanged() {
        if tab == .clipboard { reload(keepingSelection: true) }
    }

    private func reload(keepingSelection: Bool, after delay: Duration = .zero) {
        loading?.cancel()
        loading = Task { [tab, query, screenshots] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let result: [Entry]?
            do {
                result = switch tab {
                case .clipboard: try await history.items(matching: query).map(Entry.copied)
                case .screenshots: try await screenshots.recent(matching: query).map(Entry.captured)
                case .wispr: try await wispr.transcripts(matching: query).map(Entry.dictated)
                }
            } catch {
                result = nil
            }
            guard !Task.isCancelled else { return }

            if let result { await prepareThumbnails(for: result.prefix(6)) }
            guard !Task.isCancelled else { return }

            shownTab = tab
            failed = result == nil
            entries = result ?? []
            hasLoaded = true
            if !keepingSelection || !entries.contains(where: { $0.id == selection }) {
                // The latest copy, even when pinned items sit above it.
                selection = (entries.first { !$0.isPinned } ?? entries.first)?.id
                scrollTarget = entries.first?.id
            }
            if tab == .screenshots, !failed { watch(screenshots.directory) }
        }
    }

    /// A capture is only saved once its floating preview is gone, often after the panel is already open.
    private func watch(_ folder: URL) {
        guard screenshotFolder?.url != folder else { return }
        screenshotFolder = FolderWatcher(url: folder) { [weak self] in
            // The file appears a moment before macOS has finished marking it as a capture.
            if self?.tab == .screenshots { self?.reload(keepingSelection: true, after: .milliseconds(250)) }
        }
    }

    /// The ones visible at first are there when the list appears. A slow one doesn't hold it up.
    private func prepareThumbnails(for entries: ArraySlice<Entry>) async {
        let missing = entries.filter { $0.hasThumbnail && cachedThumbnail(for: $0) == nil }
        for entry in missing { Task { await thumbnail(for: entry) } }
        let deadline = ContinuousClock.now + .milliseconds(150)
        while missing.contains(where: { cachedThumbnail(for: $0) == nil }), .now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    func cachedThumbnail(for entry: Entry) -> NSImage? {
        thumbnails.object(forKey: String(describing: entry.id) as NSString)
    }

    @discardableResult
    func thumbnail(for entry: Entry) async -> NSImage? {
        if let cached = cachedThumbnail(for: entry) { return cached }
        let image: NSImage? = switch entry {
        case .copied(let item): (try? await history.thumbnail(id: item.id)).flatMap { $0 }.flatMap(NSImage.init(data:))
        case .captured(let screenshot): await screenshots.thumbnail(of: screenshot).map { NSImage(cgImage: $0, size: .zero) }
        case .dictated: nil
        }
        if let image { thumbnails.setObject(image, forKey: String(describing: entry.id) as NSString) }
        return image
    }

    // MARK: Moving around

    /// Screenshots are laid out in a grid, everything else in a list.
    var columns: Int { shownTab == .screenshots ? 2 : 1 }

    func moveSelection(by offset: Int) {
        guard let current = entries.firstIndex(where: { $0.id == selection }) else { return }
        guard entries.indices.contains(current + offset) else { return }
        selection = entries[current + offset].id
        scrollTarget = selection
    }

    /// Like a menu, there is one highlight and the mouse moves it. Entries that scroll under a resting mouse don't.
    func hover(_ entry: Entry) {
        guard NSEvent.mouseLocation != mouse else { return }
        mouse = NSEvent.mouseLocation
        selection = entry.id
    }

    func moveTab(by offset: Int) {
        let index = tabs.firstIndex(of: tab) ?? 0
        tab = tabs[(index + offset + tabs.count) % tabs.count]
    }

    // MARK: Choosing

    /// What a click or Return does.
    var primaryAction: Action { Action(pastes: !copiesOnly) }
    /// The other one, offered as a button and with ⌘Return.
    var secondaryAction: Action { Action(pastes: copiesOnly) }

    func performOnSelected(_ action: Action) {
        if let selected { perform(action, selected) }
    }

    func choose(number: Int) {
        guard shownTab == tab, entries.indices.contains(number - 1) else { return }
        perform(primaryAction, entries[number - 1])
    }

    private var selected: Entry? {
        shownTab == tab ? entries.first { $0.id == selection } : nil
    }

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

/// Calls back on the main thread when files are added to or removed from a folder.
private final class FolderWatcher {
    let url: URL
    private let source: any DispatchSourceFileSystemObject

    init?(url: URL, changed: @escaping () -> Void) {
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        self.url = url
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated(changed) }
        source.setCancelHandler { Darwin.close(descriptor) }
        source.activate()
    }

    deinit { source.cancel() }
}
