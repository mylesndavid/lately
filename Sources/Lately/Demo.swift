#if DEBUG
import AppKit
import LatelyCore

/// Shows the panel with sample data, away from the real clipboard and history. Used for screenshots:
/// `LATELY_DEMO=clipboard swift run`, or `screenshots`, or `wispr` with WISPR_DATABASE set to a sample
enum Demo {
    private static let environment = ProcessInfo.processInfo.environment
    private static var panel: ClipboardPanel?
    private static var backdrop: NSWindow?

    static var isRequested: Bool { environment["LATELY_DEMO"] != nil }

    static func run() {
        NSApp.appearance = NSAppearance(named: environment["LATELY_APPEARANCE"] == "light" ? .aqua : .darkAqua)
        Task {
            let directory = URL.temporaryDirectory.appending(path: "lately-demo-\(UUID().uuidString)")
            let history = try HistoryStore(directory: directory)
            try await fill(history)

            let wispr = environment["WISPR_DATABASE"].map { WisprFlow(url: URL(filePath: $0)) } ?? WisprFlow()
            let folder = directory.appending(path: "Screenshots")
            try fillScreenshots(folder)
            NSApp.applicationIconImage = NSImage(contentsOfFile: "Resources/AppIcon.icns")
            let model = PanelModel(history: history, wispr: wispr, screenshotDirectory: folder)
            model.prepareToOpen()
            model.canPaste = true
            switch environment["LATELY_DEMO"] {
            case "screenshots": model.tab = .screenshots
            case "wispr": model.tab = .wispr
            case "all": model.tab = .all
            default: model.tab = .clipboard
            }
            model.query = environment["LATELY_QUERY"] ?? ""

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

    private static func fillScreenshots(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let shots: [(NSSize, [NSColor], Double)] = [
            (NSSize(width: 640, height: 400), [.systemTeal, .systemBlue], 0.2), (NSSize(width: 300, height: 420), [.systemOrange, .systemYellow], 9),
            (NSSize(width: 700, height: 180), [.systemGreen, .systemMint], 42), (NSSize(width: 640, height: 400), [.systemPurple, .systemPink], 95),
            (NSSize(width: 500, height: 500), [.systemRed, .systemOrange], 1500), (NSSize(width: 640, height: 360), [.systemGray, .black], 3000),
        ]
        for (index, (size, colors, minutesAgo)) in shots.enumerated() {
            let url = folder.appending(path: "Screenshot \(index).tiff")
            try picture(size: size, colors: colors).write(to: url)
            try FileManager.default.setAttributes([.creationDate: Date.now - minutesAgo * 60], ofItemAtPath: url.path)
            setxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", "1", 1, 0, 0)
        }
    }

    /// A made-up app window.
    private static func picture(
        size: NSSize = NSSize(width: 640, height: 360), colors: [NSColor] = [.systemIndigo, .systemPink, .systemOrange]
    ) -> Data {
        NSImage(size: size, flipped: true) { bounds in
            NSGradient(colors: colors)?.draw(in: bounds, angle: 60)
            NSColor.white.withAlphaComponent(0.92).setFill()
            let window = bounds.insetBy(dx: 40, dy: 32)
            NSBezierPath(roundedRect: window, xRadius: 14, yRadius: 14).fill()
            NSColor.black.withAlphaComponent(0.18).setFill()
            for line in 0..<Int((window.height - 40) / 34) {
                let width = (window.width - 48) * [0.45, 0.95, 0.8, 0.9, 0.6][line % 5]
                NSBezierPath(
                    roundedRect: NSRect(x: window.minX + 24, y: window.minY + 26 + CGFloat(line) * 34, width: width, height: 14),
                    xRadius: 7, yRadius: 7
                ).fill()
            }
            return true
        }.tiffRepresentation ?? Data()
    }
}
#endif
