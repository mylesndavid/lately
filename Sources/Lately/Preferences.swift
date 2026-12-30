import Foundation

enum Preferences {
    /// When true, choosing an item puts it on the clipboard and leaves the pasting to you.
    static let copiesOnly = "copiesOnly"

    static let tab = "tab"

    /// Set once the screenshots folder has been read, so it is watched from launch after that.
    static let keepsScreenshots = "keepsScreenshots"

    /// While macOS shows its floating preview of a capture, the file sits in a folder no other app may read. Without the
    /// preview it is saved at once. Done a single time, so turning the preview back on under ⇧⌘5 → Options sticks.
    static func skipFloatingPreviewOnce() {
        guard !UserDefaults.standard.bool(forKey: "skippedFloatingPreview") else { return }
        UserDefaults.standard.set(true, forKey: "skippedFloatingPreview")
        UserDefaults(suiteName: "com.apple.screencapture")?.set(false, forKey: "show-thumbnail")
    }
}
