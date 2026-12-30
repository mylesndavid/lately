import AppKit
import ClipboardCore

/// macOS has no notification for copies, so this compares a counter a few times a second.
final class ClipboardMonitor {
    private let pasteboard = NSPasteboard.general
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?
    /// Without this, macOS slows the timer of an app with no windows and quick copies are missed.
    private let activity = ProcessInfo.processInfo.beginActivity(
        options: .userInitiatedAllowingIdleSystemSleep, reason: "Recording copies")

    /// Copies are delivered one at a time, in the order they were made.
    func start(_ receive: @escaping (Clip, _ source: String?) async -> Void) {
        let (copies, continuation) = AsyncStream.makeStream(of: (Clip, String?).self)
        Task {
            for await (clip, source) in copies { await receive(clip, source) }
        }

        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.pasteboard.changeCount != self.lastChange else { return }
                self.lastChange = self.pasteboard.changeCount
                guard let clip = Clip(pasteboard: self.pasteboard) else { return }
                continuation.yield((clip, NSWorkspace.shared.frontmostApplication?.bundleIdentifier))
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Call after writing to the clipboard ourselves.
    func ignoreCurrentContents() {
        lastChange = pasteboard.changeCount
    }
}
