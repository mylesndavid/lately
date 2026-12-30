import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One row of the history. The full contents stay on disk until they are pasted.
public struct HistoryItem: Identifiable, Sendable, Equatable {
    public let id: Int64
    public let kind: Clip.Kind
    /// The beginning of the text, or the paths of copied files. Empty for images.
    public let preview: String
    /// Bundle identifier of the app it was copied from.
    public let source: String?
    public let date: Date
    public let isPinned: Bool
}

/// The clipboard history, kept in a SQLite file only the current user can read.
public actor HistoryStore {
    /// Pinned items don't count.
    public static let capacity = 500

    private let database: Database

    public init(directory: URL) throws {
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let url = directory.appending(path: "history.sqlite")
        database = try Database(url: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)

        // Deleted copies are overwritten and their space given back, not left in the file.
        try database.run("PRAGMA auto_vacuum = FULL")
        try database.run("PRAGMA secure_delete = ON")
        try database.run("PRAGMA foreign_keys = ON")
        try database.run("""
            CREATE TABLE IF NOT EXISTS items (
                id INTEGER PRIMARY KEY,
                digest BLOB NOT NULL UNIQUE,
                kind INTEGER NOT NULL,
                text TEXT,
                thumbnail BLOB,
                source TEXT,
                date REAL NOT NULL,
                pinned INTEGER NOT NULL DEFAULT 0
            )
            """)
        try database.run("CREATE INDEX IF NOT EXISTS items_by_date ON items (pinned, date)")
        try database.run("""
            CREATE TABLE IF NOT EXISTS representations (
                item_id INTEGER NOT NULL REFERENCES items (id) ON DELETE CASCADE,
                position INTEGER NOT NULL,
                type TEXT NOT NULL,
                data BLOB NOT NULL
            )
            """)
        try database.run("CREATE INDEX IF NOT EXISTS representations_by_item ON representations (item_id)")
        try database.run("""
            CREATE TABLE IF NOT EXISTS screenshots (
                id INTEGER PRIMARY KEY,
                name TEXT NOT NULL,
                thumbnail BLOB,
                image BLOB NOT NULL
            )
            """)
    }

    // MARK: Reading

    /// Pinned items first, then newest first.
    public func items(matching query: String = "") throws -> [HistoryItem] {
        let search = SearchTerms(query, column: "text")
        return try database.query("""
            SELECT id, kind, substr(text, 1, 600), source, date, pinned FROM items
            WHERE \(search.condition) ORDER BY pinned DESC, date DESC
            """, search.arguments
        ) { row in
            HistoryItem(
                id: row.int(0),
                kind: Clip.Kind(rawValue: row.int(1)) ?? .text,
                preview: row.string(2) ?? "",
                source: row.string(3),
                date: Date(timeIntervalSince1970: row.double(4)),
                isPinned: row.int(5) != 0
            )
        }
    }

    public func clip(id: Int64) throws -> Clip? {
        let rows = try database.query(
            "SELECT position, type, data FROM representations WHERE item_id = ? ORDER BY position, rowid", [.int(id)]
        ) { row in
            (position: row.int(0), representation: Clip.Representation(type: row.string(1) ?? "", data: row.data(2) ?? Data()))
        }
        guard !rows.isEmpty else { return nil }
        let items = Dictionary(grouping: rows, by: \.position).sorted { $0.key < $1.key }
        return Clip(items: items.map { $0.value.map(\.representation) })
    }

    public func thumbnail(id: Int64) throws -> Data? {
        try database.query("SELECT thumbnail FROM items WHERE id = ?", [.int(id)]) { $0.data(0) }.first ?? nil
    }

    // MARK: Writing

    /// Copying something that is already in the history moves it to the top instead of repeating it.
    public func add(_ clip: Clip, source: String?, date: Date = .now) throws {
        let clip = clip.compressed()
        let digest = SQLValue.blob(clip.digest)

        try database.transaction {
            let existing = try database.query("SELECT id FROM items WHERE digest = ?", [digest]) { $0.int(0) }.first
            let id: Int64
            if let existing {
                id = existing
                try database.run(
                    "UPDATE items SET date = ?, source = ? WHERE id = ?",
                    [.real(date.timeIntervalSince1970), .text(orNull: source), .int(id)])
                try database.run("DELETE FROM representations WHERE item_id = ?", [.int(id)])
            } else {
                try database.run(
                    "INSERT INTO items (digest, kind, text, thumbnail, source, date) VALUES (?, ?, ?, ?, ?, ?)",
                    [
                        digest, .int(clip.kind.rawValue), .text(orNull: clip.plainText),
                        .blob(orNull: clip.imageData.flatMap(makeThumbnail(of:))),
                        .text(orNull: source), .real(date.timeIntervalSince1970),
                    ])
                id = database.lastInsertedID
            }
            for (position, item) in clip.items.enumerated() {
                for representation in item {
                    try database.run(
                        "INSERT INTO representations (item_id, position, type, data) VALUES (?, ?, ?, ?)",
                        [.int(id), .int(Int64(position)), .text(representation.type), .blob(representation.data)])
                }
            }
            try database.run("""
                DELETE FROM items WHERE pinned = 0 AND id NOT IN
                    (SELECT id FROM items WHERE pinned = 0 ORDER BY date DESC LIMIT \(Self.capacity))
                """)
        }
    }

    /// Moves an item to the top after it was pasted.
    public func touch(id: Int64, date: Date = .now) throws {
        try database.run("UPDATE items SET date = ? WHERE id = ?", [.real(date.timeIntervalSince1970), .int(id)])
    }

    public func setPinned(_ pinned: Bool, id: Int64) throws {
        try database.run("UPDATE items SET pinned = ? WHERE id = ?", [.int(pinned ? 1 : 0), .int(id)])
    }

    public func delete(id: Int64) throws {
        try database.run("DELETE FROM items WHERE id = ?", [.int(id)])
    }

    /// Removes everything that isn't pinned.
    public func clear() throws {
        try database.run("DELETE FROM items WHERE pinned = 0")
    }

    // MARK: Screenshots

    func screenshots() throws -> [Screenshot] {
        try database.query("SELECT id, name FROM screenshots") {
            Screenshot(id: $0.int(0), name: $0.string(1) ?? "", file: nil)
        }
    }

    func screenshotThumbnail(id: Int64) throws -> Data? {
        try database.query("SELECT thumbnail FROM screenshots WHERE id = ?", [.int(id)]) { $0.data(0) }.first ?? nil
    }

    func screenshotImage(id: Int64) throws -> Data? {
        try database.query("SELECT image FROM screenshots WHERE id = ?", [.int(id)]) { $0.data(0) }.first ?? nil
    }

    /// Stored as HEIC, about a seventh of the size of the PNG that macOS saves and hard to tell apart from it.
    func keep(_ screenshot: Screenshot, image: Data) throws {
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
            let full = CGImageSourceCreateImageAtIndex(source, 0, nil), let copy = encode(full, as: .heic, quality: 0.8)
        else { return }
        try database.run(
            "INSERT OR REPLACE INTO screenshots (id, name, thumbnail, image) VALUES (?, ?, ?, ?)",
            [.int(screenshot.id), .text(screenshot.name), .blob(orNull: makeThumbnail(of: image)), .blob(copy)])
        try database.run("""
            DELETE FROM screenshots WHERE id NOT IN
                (SELECT id FROM screenshots ORDER BY id DESC LIMIT \(Screenshots.capacity))
            """)
    }

    func deleteScreenshot(id: Int64) throws {
        try database.run("DELETE FROM screenshots WHERE id = ?", [.int(id)])
    }
}

// MARK: - Preparing a copy for storage

extension Clip {
    /// The same words count as the same copy, whatever styling came with them.
    fileprivate var digest: Data {
        var hash = SHA256()
        hash.update(data: Data([UInt8(kind.rawValue)]))
        hash.update(data: imageData ?? Data((plainText ?? "").utf8))
        return Data(hash.finalize())
    }

    /// TIFF images arrive uncompressed, often tens of megabytes. PNG keeps every pixel.
    fileprivate func compressed() -> Clip {
        guard kind == .image, let original = items.first?.first, original.type == UTIs.tiff,
            let source = CGImageSourceCreateWithData(original.data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let png = encode(image, as: .png)
        else { return self }
        return Clip(items: [[Representation(type: UTIs.png, data: png)]])
    }
}

private func makeThumbnail(of image: Data) -> Data? {
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 720,
    ]
    guard let source = CGImageSourceCreateWithData(image as CFData, nil),
        let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    return encode(thumbnail, as: .heic) ?? encode(thumbnail, as: .png)
}

func encode(_ image: CGImage, as type: UTType, quality: Double? = nil) -> Data? {
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
    let options = quality.map { [kCGImageDestinationLossyCompressionQuality: $0] as CFDictionary }
    CGImageDestinationAddImage(destination, image, options)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
}
