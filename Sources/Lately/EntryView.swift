import LatelyCore
import SwiftUI

struct EntryView: View {
    let entry: Entry
    let model: PanelModel
    let number: Int?

    @State private var isHovering = false

    private var isSelected: Bool { model.selection == entry.id }

    var body: some View {
        layout
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.3)) : AnyShapeStyle(.primary.opacity(0.07)),
                in: .rect(cornerRadius: 12))
            .contentShape(.rect)
            .onTapGesture {
                var action = model.primaryAction
                action.asPlainText = NSEvent.modifierFlags.contains(.shift)
                model.perform(action, entry)
            }
            // Floats above the content, so nothing moves when it comes and goes.
            .overlay(alignment: .topTrailing) { toolbar.padding(6) }
            .onContinuousHover { phase in
                if case .active = phase {
                    isHovering = true
                    model.hover(entry)
                } else {
                    isHovering = false
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Content

    @ViewBuilder private var layout: some View {
        switch entry {
        case .captured where model.columns == 1:
            row { AppIcon(bundleIdentifier: Screenshots.bundleIdentifier) } content: {
                Thumbnail(entry: entry, model: model, alignment: .leading).accessibilityLabel("Screenshot")
            }
        case .captured(let screenshot):
            VStack(spacing: 6) {
                Thumbnail(entry: entry, model: model, alignment: .center)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(screenshot.name)
                age
            }
            .padding(8)
        case .copied(let item):
            row { icon(for: item) } content: { content(of: item) }
        case .dictated(let transcript):
            // Among other kinds, what it is matters more than where it went.
            row { AppIcon(bundleIdentifier: model.shownTab == .all ? WisprFlow.bundleIdentifier : transcript.app) } content: { text(transcript.text) }
        }
    }

    private func row(@ViewBuilder icon: () -> some View, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 10) {
            icon().frame(width: 20, height: 20)
            content().frame(maxWidth: .infinity, alignment: .leading)
            age.frame(height: 20)
        }
        .padding(10)
    }

    @ViewBuilder private func icon(for item: HistoryItem) -> some View {
        if item.kind == .files {
            Image(nsImage: NSWorkspace.shared.icon(forFile: paths(of: item).first ?? "")).resizable()
        } else {
            AppIcon(bundleIdentifier: item.source)
        }
    }

    @ViewBuilder private func content(of item: HistoryItem) -> some View {
        switch item.kind {
        case .text: text(item.preview)
        case .files: text(paths(of: item).map { ($0 as NSString).lastPathComponent }.joined(separator: "\n"))
        case .image: Thumbnail(entry: entry, model: model, alignment: .leading).accessibilityLabel("Image")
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

    /// The number takes the place of the age without changing its width.
    private var age: some View {
        HStack(spacing: 4) {
            if entry.isPinned { Image(systemName: "pin.fill").accessibilityLabel("Pinned") }
            Text(ageText)
        }
        .opacity(number == nil ? 1 : 0)
        .overlay(alignment: .trailing) {
            if let number { Text("⌘\(number)").fixedSize() }
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    /// The largest unit only: 5m, 3h, 2d.
    private var ageText: String {
        let seconds = Date.now.timeIntervalSince(entry.date)
        guard seconds >= 60 else { return "now" }
        return Duration.seconds(seconds).formatted(
            .units(allowed: [.weeks, .days, .hours, .minutes], width: .narrow, maximumUnitCount: 1,
                fractionalPart: .hide(rounded: .down)))
    }

    // MARK: Actions

    @ViewBuilder private var toolbar: some View {
        if let feedback = model.feedback, feedback.entry == entry.id {
            Group {
                switch feedback.stage {
                case .preparing: ProgressView().controlSize(.small).accessibilityLabel("Downloading")
                case .copied: Label("Copied", systemImage: "checkmark")
                }
            }
            .font(.system(size: 12, weight: .medium))
            .frame(height: 24)
            .padding(.horizontal, 8)
            .modifier(Floating())
        } else if isHovering, isSelected, model.feedback == nil {
            HStack(spacing: 0) {
                if model.secondaryAction.pastes {
                    button("Paste", symbol: "arrow.turn.down.left", keys: "⌘↩") { model.perform(model.secondaryAction, entry) }
                } else {
                    button("Copy", symbol: "doc.on.doc", keys: "⌘↩") { model.perform(model.secondaryAction, entry) }
                }
                if case .copied(let item) = entry {
                    button(item.isPinned ? "Unpin" : "Pin", symbol: item.isPinned ? "pin.slash" : "pin", keys: "⌘P") {
                        model.togglePin(item)
                    }
                }
                if entry.isDeletable {
                    button("Delete", symbol: "trash", keys: "⌘⌫", color: .red) { model.delete(entry) }
                }
            }
            .modifier(Floating())
        }
    }

    private func button(
        _ title: String, symbol: String, keys: String, color: Color = .primary, action: @escaping () -> Void
    ) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(IconButtonStyle(hoverColor: color))
            .help("\(title)  \(keys)")
    }

    private struct Floating: ViewModifier {
        func body(content: Content) -> some View {
            content
                .padding(2)
                .background(Color(nsColor: .windowBackgroundColor), in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.12)) }
                .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
        }
    }
}

private struct Thumbnail: View {
    let entry: Entry
    let model: PanelModel
    let alignment: Alignment
    @State private var image: NSImage?

    var body: some View {
        ZStack(alignment: alignment) {
            Color.clear
            if let image = image ?? model.cachedThumbnail(for: entry) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
            }
        }
        .frame(height: 104)
        .task(id: entry.id) {
            image = await model.thumbnail(for: entry)
            // One that is on its way to iCloud has none for a few seconds.
            var attempts = 0
            while image == nil, attempts < 10, !Task.isCancelled {
                attempts += 1
                try? await Task.sleep(for: .seconds(1))
                image = await model.thumbnail(for: entry)
            }
        }
    }
}

struct AppIcon: View {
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
