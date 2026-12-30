import Foundation

public struct Transcript: Identifiable, Sendable, Equatable {
    public let id: String
    public let text: String
    /// Bundle identifier of the app it was dictated into.
    public let app: String?
    public let date: Date
}

/// Reads recent dictations from Wispr Flow's own local database. Never writes to it.
public struct WisprFlow: Sendable {
    public static let bundleIdentifier = "com.electron.wispr-flow"

    private let url: URL

    public init(url: URL = .applicationSupportDirectory.appending(path: "Wispr Flow/flow.sqlite")) {
        self.url = url
    }

    public var isInstalled: Bool { FileManager.default.fileExists(atPath: url.path) }

    @concurrent
    public func transcripts(matching query: String = "") async throws -> [Transcript] {
        // Flow keeps the raw recognition when formatting failed, and nothing when a dictation was cancelled.
        let text = "coalesce(nullif(formattedText, ''), asrText, '')"
        let search = SearchTerms(query, column: text)
        return try Database(url: url, readOnly: true).query("""
            SELECT transcriptEntityId, \(text), app, unixepoch(timestamp) FROM History
            WHERE isArchived = 0 AND \(text) <> '' AND \(search.condition)
            ORDER BY timestamp DESC LIMIT 200
            """, search.arguments
        ) { row in
            Transcript(
                id: row.string(0) ?? "",
                text: (row.string(1) ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                app: row.string(2),
                date: Date(timeIntervalSince1970: row.double(3))
            )
        }
    }
}
