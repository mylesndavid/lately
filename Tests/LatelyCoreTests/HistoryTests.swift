import AppKit
import Foundation
import Testing

@testable import LatelyCore

struct HistoryTests {
    private let directory = URL.temporaryDirectory.appending(path: "clipboard-tests-\(UUID().uuidString)")

    @Test func `survives a restart exactly as copied`() async throws {
        let clip = Clip(items: [
            [.init(type: "public.utf8-plain-text", data: Data("héllo 👋".utf8)), .init(type: "public.html", data: Data("<b>héllo</b>".utf8))],
            [.init(type: "public.utf8-plain-text", data: Data("second".utf8))],
        ])
        try await HistoryStore(directory: directory).add(clip, source: "com.apple.Notes")

        let reopened = try HistoryStore(directory: directory)
        let item = try #require(try await reopened.items().first)
        #expect(try await reopened.clip(id: item.id) == clip)
        #expect(item.source == "com.apple.Notes")
    }

    @Test func `pinned items survive clearing and a full history`() async throws {
        let store = try HistoryStore(directory: directory)
        try await store.add(Clip(text: "keep me"), source: nil, date: .distantPast)
        let pinned = try #require(try await store.items().first)
        try await store.setPinned(true, id: pinned.id)

        for number in 0..<(HistoryStore.capacity + 5) {
            try await store.add(Clip(text: "copy \(number)"), source: nil, date: Date(timeIntervalSince1970: Double(number)))
        }
        let full = try await store.items()
        #expect(full.count == HistoryStore.capacity + 1)
        #expect(full.first?.preview == "keep me")
        #expect(full.last?.preview == "copy 5")

        try await store.clear()
        #expect(try await store.items().map(\.preview) == ["keep me"])
    }

    @Test func `copying the same thing again moves it up`() async throws {
        let store = try HistoryStore(directory: directory)
        for (second, text) in ["a", "b", "a"].enumerated() {
            try await store.add(Clip(text: text), source: nil, date: Date(timeIntervalSince1970: Double(second)))
        }
        #expect(try await store.items().map(\.preview) == ["a", "b"])
    }

    @Test func `search matches every word and treats symbols literally`() async throws {
        let store = try HistoryStore(directory: directory)
        try await store.add(Clip(text: "Save 100% today"), source: nil)
        try await store.add(Clip(text: "Save 1000 files"), source: nil)
        #expect(try await store.items(matching: "today save").count == 1)
        #expect(try await store.items(matching: "100%").map(\.preview) == ["Save 100% today"])
    }

    @Test func `only the current user can read the file, and deleted text is gone from it`() async throws {
        let store = try HistoryStore(directory: directory)
        try await store.add(Clip(text: "correct horse battery staple"), source: nil)
        let file = directory.appending(path: "history.sqlite")
        #expect(try Data(contentsOf: file).range(of: Data("battery staple".utf8)) != nil)

        try await store.clear()
        #expect(try Data(contentsOf: file).range(of: Data("battery staple".utf8)) == nil)
        let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)
    }
}

struct PasteboardTests {
    private let pasteboard = NSPasteboard.withUniqueName()

    @Test(arguments: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"])
    func `passwords and temporary copies are never recorded`(marker: String) {
        pasteboard.setString("hunter2", forType: .string)
        pasteboard.setData(Data(), forType: .init(marker))
        #expect(Clip(pasteboard: pasteboard) == nil)
    }

    @Test func `text, files and images come back as they went in`() throws {
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
        let clips = [
            Clip(items: [[.init(type: "public.utf8-plain-text", data: Data("a".utf8)), .init(type: "public.rtf", data: Data("{\\rtf1 a}".utf8))]]),
            Clip(items: ["/Applications", "/Users"].map {
                [.init(type: "public.file-url", data: Data(URL(filePath: $0).absoluteString.utf8))]
            }),
            Clip(items: [[.init(type: "public.png", data: png)]]),
        ]
        for (clip, kind) in zip(clips, [Clip.Kind.text, .files, .image]) {
            clip.write(to: pasteboard)
            let read = try #require(Clip(pasteboard: pasteboard))
            #expect(read == clip)
            #expect(read.kind == kind)
        }
        clips[0].write(to: pasteboard, asPlainText: true)
        #expect(pasteboard.data(forType: .rtf) == nil)
    }
}

struct ScreenshotTests {
    @Test func `a screenshot can still be pasted after its file is gone`() async throws {
        let folder = URL.temporaryDirectory.appending(path: "lately-tests-\(UUID().uuidString)")
        let history = try HistoryStore(directory: folder.appending(path: "store"))
        let screenshots = Screenshots(directory: folder, history: history)

        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
        let capture = folder.appending(path: "capture.png")
        try png.write(to: capture)
        setxattr(capture.path, "com.apple.metadata:kMDItemIsScreenCapture", "1", 1, 0, 0)
        try png.write(to: folder.appending(path: "holiday photo.png"))

        try await screenshots.keepNew()
        try FileManager.default.removeItem(at: capture)

        let kept = try await screenshots.recent()
        #expect(kept.map(\.name) == ["capture.png"])
        let screenshot = try #require(kept.first)
        #expect(screenshot.file == nil)
        #expect(await screenshots.thumbnail(of: screenshot) != nil)
        #expect(try await screenshots.clip(of: screenshot).kind == .image)

        try await screenshots.delete(screenshot)
        #expect(try await screenshots.recent().isEmpty)
    }
}
