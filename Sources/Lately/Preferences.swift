import Foundation

enum Preferences {
    /// When true, choosing an item puts it on the clipboard and leaves the pasting to you.
    static let copiesOnly = "copiesOnly"

    /// macOS's own "Show Floating Thumbnail" option. While it is on, a capture is only saved once the preview is gone,
    /// and until then it sits in a folder no other app may read.
    static var showsFloatingPreview: Bool {
        get {
            UserDefaults(suiteName: "com.apple.screencapture")?.object(forKey: "show-thumbnail") as? Bool ?? true
        }
        set { UserDefaults(suiteName: "com.apple.screencapture")?.set(newValue, forKey: "show-thumbnail") }
    }
}
