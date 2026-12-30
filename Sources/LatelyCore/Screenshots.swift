import Foundation
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers

public struct Screenshot: Identifiable, Sendable, Equatable {
    /// When it was taken, in microseconds. Stays the same when the file is renamed or moves to iCloud.
    public let id: Int64
    public let name: String
    /// Nil once the file is gone and only Lately's copy is left.
    public let file: URL?

    public var date: Date { Date(timeIntervalSince1970: Double(id) / 1_000_000) }
}

/// The screenshots macOS saves with ⇧⌘3, ⇧⌘4 and ⇧⌘5, together with a small copy of each that Lately keeps.
///
/// The copy is what makes them last: people delete the files, and iCloud offloads them within a minute when space is low.
public struct Screenshots: Sendable {
    public static let bundleIdentifier = "com.apple.screenshot.launcher"
    public static let capacity = 200

    public let directory: URL
    private let history: HistoryStore

    public init(directory: URL = Self.systemDirectory, history: HistoryStore) {
        self.directory = directory
        self.history = history
    }

    /// The folder picked in the Screenshot app's options, which starts out as the Desktop.
    public static var systemDirectory: URL {
        guard let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !path.isEmpty
        else { return .desktopDirectory }
        return URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    /// Newest first. Throws only when there is nothing to show because the folder can't be read.
    @concurrent
    public func recent(matching query: String = "") async throws -> [Screenshot] {
        let kept = try await history.screenshots()
        let files: [Screenshot]
        do { files = try captures() } catch where !kept.isEmpty { files = [] }

        let words = query.split(whereSeparator: \.isWhitespace)
        return Dictionary((files + kept).map { ($0.id, $0) }, uniquingKeysWith: { file, _ in file }).values
            .filter { screenshot in words.allSatisfy { screenshot.name.localizedStandardContains($0) } }
            .sorted { $0.id > $1.id }
            .prefix(Self.capacity)
            .map(\.self)
    }

    /// Copies captures that aren't kept yet. Skips files in iCloud, because reading them would download them.
    @concurrent
    public func keepNew() async throws {
        let kept = Set(try await history.screenshots().map(\.id))
        for screenshot in try await recent() where !kept.contains(screenshot.id) {
            guard let file = screenshot.file, !Self.isOffloaded(file), let data = try? Data(contentsOf: file) else { continue }
            try await history.keep(screenshot, image: data)
        }
    }

    /// Nil when there is none yet, which happens for a moment while iCloud takes over a new file.
    public func thumbnail(of screenshot: Screenshot) async -> CGImage? {
        if let kept = try? await history.screenshotThumbnail(id: screenshot.id) { return Self.image(from: kept) }
        guard let file = screenshot.file else { return nil }
        // Quick Look has these ready even for files in iCloud.
        let request = QLThumbnailGenerator.Request(
            fileAt: file, size: CGSize(width: 360, height: 360), scale: 2, representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }

    /// The original when it is on this Mac, then Lately's copy, and only then a download from iCloud.
    @concurrent
    public func clip(of screenshot: Screenshot) async throws -> Clip {
        if let file = screenshot.file, !Self.isOffloaded(file), let clip = try? Self.clip(from: file) { return clip }
        // Few apps accept a pasted HEIC.
        if let kept = try await history.screenshotImage(id: screenshot.id),
            let png = Self.image(from: kept).flatMap({ encode($0, as: .png) })
        {
            return Clip(items: [[.init(type: UTType.png.identifier, data: png)]])
        }
        guard let file = screenshot.file else { throw CocoaError(.fileNoSuchFile) }
        return try Self.clip(from: file)
    }

    /// Removes Lately's copy and moves the file to the Trash.
    @concurrent
    public func delete(_ screenshot: Screenshot) async throws {
        if let file = screenshot.file, FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.trashItem(at: file, resultingItemURL: nil)
        }
        try await history.deleteScreenshot(id: screenshot.id)
    }

    // MARK: Files

    private func captures() throws -> [Screenshot] {
        try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentTypeKey, .creationDateKey], options: .skipsHiddenFiles
        ).compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.contentTypeKey, .creationDateKey]),
                values.contentType?.conforms(to: .image) == true, let date = values.creationDate, Self.isScreenCapture(url)
            else { return nil }
            return Screenshot(
                id: Int64((date.timeIntervalSince1970 * 1_000_000).rounded()), name: url.lastPathComponent, file: url)
        }
    }

    /// macOS marks every capture, so this works in any language and after renaming.
    private static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }

    private static func isOffloaded(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_flags & UInt32(SF_DATALESS) != 0
    }

    private static func clip(from file: URL) throws -> Clip {
        let type = try file.resourceValues(forKeys: [.contentTypeKey]).contentType ?? .png
        return Clip(items: [[.init(type: type.identifier, data: try Data(contentsOf: file))]])
    }

    private static func image(from data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }
}
