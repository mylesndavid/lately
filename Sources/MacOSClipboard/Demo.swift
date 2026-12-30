#if DEBUG
import AppKit
import ClipboardCore

/// Shows the panel with sample data, away from the real clipboard and history. Used for screenshots:
/// `CLIPBOARD_DEMO=clipboard swift run` or `CLIPBOARD_DEMO=wispr WISPR_DATABASE=… swift run`
enum Demo {
    private static let environment = ProcessInfo.processInfo.environment
    private static var panel: ClipboardPanel?
    private static var backdrop: NSWindow?

    static var isRequested: Bool { environment["CLIPBOARD_DEMO"] != nil }

    static func run() {
        NSApp.appearance = NSAppearance(named: environment["CLIPBOARD_APPEARANCE"] == "light" ? .aqua : .darkAqua)
        Task {
            let directory = URL.temporaryDirectory.appending(path: "clipboard-demo-\(UUID().uuidString)")
            let history = try HistoryStore(directory: directory)
            try await fill(history)

            let wispr = environment["WISPR_DATABASE"].map { WisprFlow(url: URL(filePath: $0)) } ?? WisprFlow()
            let model = PanelModel(history: history, wispr: wispr)
            model.prepareToOpen()
            model.canPaste = true
            if environment["CLIPBOARD_DEMO"] == "wispr" { model.tab = .wispr }
            model.query = environment["CLIPBOARD_QUERY"] ?? ""

            let panel = ClipboardPanel(model: model)
            panel.center()
            showBackdrop(behind: panel)
            // Leaves the keyboard with whatever app is in front.
            panel.orderFrontRegardless()
            self.panel = panel
        }
    }

    private static func showBackdrop(behind panel: NSPanel) {
        let frame = panel.frame.insetBy(dx: -60, dy: -60)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .floating
        window.contentView = NSImageView(image: NSImage(size: frame.size, flipped: false) { bounds in
            NSGradient(colors: [.systemTeal, .systemBlue, .systemPurple])?.draw(in: bounds, angle: 50)
            return true
        })
        window.orderFrontRegardless()
        backdrop = window
        let top = (NSScreen.screens.first?.frame.maxY ?? 0) - frame.maxY
        print("region \(Int(frame.minX)),\(Int(top)),\(Int(frame.width)),\(Int(frame.height))")
        fflush(stdout)
    }

    private static func fill(_ history: HistoryStore) async throws {
        func add(_ clip: Clip, _ source: String, minutesAgo: Double) async throws {
            try await history.add(clip, source: source, date: .now - minutesAgo * 60)
        }
        let file = Clip.Representation(
            type: "public.file-url", data: Data(URL(filePath: "/Applications/Safari.app").absoluteString.utf8))
        let image = Clip.Representation(type: "public.tiff", data: picture())

        try await add(Clip(text: "742 Evergreen Terrace, Springfield"), "com.apple.Notes", minutesAgo: 9000)
        if let address = try await history.items().first { try await history.setPinned(true, id: address.id) }
        try await add(Clip(text: "brew upgrade && brew cleanup"), "com.apple.Terminal", minutesAgo: 1500)
        try await add(Clip(items: [[file]]), "com.apple.finder", minutesAgo: 130)
        try await add(
            Clip(text: "Hi Sam, thanks for sending the draft over. I read it on the train this morning and the second half is much stronger now. Two small things before it goes out: the intro still mentions March, and the chart on page four needs a source."),
            "com.apple.mail", minutesAgo: 48)
        try await add(Clip(items: [[image]]), "com.apple.Preview", minutesAgo: 21)
        try await add(
            Clip(text: "func greet(_ name: String) -> String {\n    \"Hello, \\(name)!\"\n}"), "com.apple.dt.Xcode", minutesAgo: 6)
        try await add(Clip(text: "https://developer.apple.com/design/human-interface-guidelines"), "com.apple.Safari", minutesAgo: 0)
    }

    private static func picture() -> Data {
        NSImage(size: NSSize(width: 640, height: 360), flipped: false) { bounds in
            NSGradient(colors: [.systemIndigo, .systemPink, .systemOrange])?.draw(in: bounds, angle: 60)
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(ovalIn: NSRect(x: 430, y: 190, width: 90, height: 90)).fill()
            return true
        }.tiffRepresentation ?? Data()
    }
}
#endif
