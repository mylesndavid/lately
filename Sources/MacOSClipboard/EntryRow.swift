import ClipboardCore
import SwiftUI

struct EntryRow: View {
    let entry: Entry
    let model: PanelModel
    let isSelected: Bool
    let number: Int?

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            icon.frame(width: 20, height: 20)
            content.frame(maxWidth: .infinity, alignment: .leading)
            trailing.frame(height: 20)
        }
        .padding(10)
        .background(background, in: .rect(cornerRadius: 12))
        .contentShape(.rect)
        .onTapGesture { model.choose(entry, NSEvent.modifierFlags.contains(.shift)) }
        .onHover { isHovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(Color.accentColor.opacity(0.3)) }
        return AnyShapeStyle(.primary.opacity(isHovering ? 0.11 : 0.07))
    }

    // MARK: Content

    @ViewBuilder private var icon: some View {
        switch entry {
        case .copied(let item) where item.kind == .files:
            Image(nsImage: NSWorkspace.shared.icon(forFile: paths(of: item).first ?? "")).resizable()
        case .copied(let item):
            AppIcon(bundleIdentifier: item.source)
        case .dictated(let transcript):
            AppIcon(bundleIdentifier: transcript.app)
        }
    }

    @ViewBuilder private var content: some View {
        switch entry {
        case .copied(let item) where item.kind == .image:
            Thumbnail(item: item, model: model)
        case .copied(let item) where item.kind == .files:
            text(paths(of: item).map { ($0 as NSString).lastPathComponent }.joined(separator: "\n"))
        case .copied(let item):
            text(item.preview)
        case .dictated(let transcript):
            text(transcript.text)
        }
    }

    private func text(_ string: String) -> some View {
        Text(string.trimmingCharacters(in: .whitespacesAndNewlines))
            .font(.system(size: 13))
            .lineLimit(3)
            .padding(.vertical, 2)
    }

    private func paths(of item: HistoryItem) -> [String] {
        item.preview.split(separator: "\n").map(String.init)
    }

    // MARK: Trailing

    @ViewBuilder private var trailing: some View {
        if let number {
            Text("⌘\(number)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        } else if isHovering, case .copied(let item) = entry {
            HStack(spacing: 2) {
                button(item.isPinned ? "Unpin" : "Pin", symbol: item.isPinned ? "pin.slash" : "pin", keys: "⌘P") {
                    model.togglePin(item)
                }
                button("Delete", symbol: "trash", keys: "⌘⌫") { model.delete(item) }
            }
        } else {
            HStack(spacing: 4) {
                if entry.isPinned { Image(systemName: "pin.fill").accessibilityLabel("Pinned") }
                Text(age)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func button(_ title: String, symbol: String, keys: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).frame(width: 24, height: 24).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help("\(title)  \(keys)")
        .accessibilityLabel(title)
    }

    /// The largest unit only: 5m, 3h, 2d.
    private var age: String {
        let seconds = Date.now.timeIntervalSince(entry.date)
        guard seconds >= 60 else { return "now" }
        return Duration.seconds(seconds).formatted(
            .units(allowed: [.weeks, .days, .hours, .minutes], width: .narrow, maximumUnitCount: 1,
                fractionalPart: .hide(rounded: .down)))
    }
}

private struct Thumbnail: View {
    let item: HistoryItem
    let model: PanelModel
    @State private var image: NSImage?

    var body: some View {
        ZStack(alignment: .leading) {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
            }
        }
        .frame(height: 110)
        .task(id: item.id) { image = await model.thumbnail(for: item) }
        .accessibilityLabel("Image")
    }
}

private struct AppIcon: View {
    let bundleIdentifier: String?

    private static var cache: [String: NSImage] = [:]

    var body: some View {
        if let icon {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "doc.on.clipboard").foregroundStyle(.secondary)
        }
    }

    private var icon: NSImage? {
        guard let bundleIdentifier else { return nil }
        if let cached = Self.cache[bundleIdentifier] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        Self.cache[bundleIdentifier] = icon
        return icon
    }
}
