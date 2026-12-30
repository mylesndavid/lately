import Foundation
import QuickLookThumbnailing
import UniformTypeIdentifiers

public struct Screenshot: Identifiable, Sendable, Equatable {
    public let url: URL
    public let date: Date

    public var id: URL { url }
}

/// The screenshots macOS saves with ⇧⌘3, ⇧⌘4 and ⇧⌘5.
public struct Screenshots: Sendable {
    public static let bundleIdentifier = "com.apple.screenshot.launcher"

    public let directory: URL

    public init(directory: URL = Self.systemDirectory) {
        self.directory = directory
    }

    /// The folder picked in the Screenshot app's options, which starts out as the Desktop.
    public static var systemDirectory: URL {
        guard let path = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !path.isEmpty
        else { return .desktopDirectory }
        return URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
    }

    /// Newest first.
    @concurrent
    public func recent(matching query: String = "") async throws -> [Screenshot] {
        let words = query.split(whereSeparator: \.isWhitespace)
        let files = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentTypeKey, .creationDateKey], options: .skipsHiddenFiles)
        return files
            .compactMap { url -> Screenshot? in
                guard let values = try? url.resourceValues(forKeys: [.contentTypeKey, .creationDateKey]),
                    values.contentType?.conforms(to: .image) == true,
                    words.allSatisfy({ url.lastPathComponent.localizedStandardContains($0) })
                else { return nil }
                return Screenshot(url: url, date: values.creationDate ?? .distantPast)
            }
            .sorted { $0.date > $1.date }
            .lazy.filter { Self.isScreenCapture($0.url) }
            .prefix(100)
            .map(\.self)
    }

    /// Quick Look has these ready even for files that iCloud has offloaded. Reading the file would download it.
    public func thumbnail(of screenshot: Screenshot) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: screenshot.url, size: CGSize(width: 360, height: 360), scale: 2, representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }

    /// macOS marks every capture, so this works in any language and after renaming.
    private static func isScreenCapture(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }
}

extension Clip {
    @concurrent
    public static func image(at url: URL) async throws -> Clip {
        let type = try url.resourceValues(forKeys: [.contentTypeKey]).contentType ?? .png
        return Clip(items: [[Representation(type: type.identifier, data: try Data(contentsOf: url))]])
    }
}
