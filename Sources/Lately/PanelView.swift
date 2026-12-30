import LatelyCore
import SwiftUI

struct PanelView: View {
    @Bindable var model: PanelModel
    @FocusState private var isSearching: Bool

    private static let fade: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            header
            list
            if !model.canPaste, !model.copiesOnly { permission }
        }
        .frame(width: ClipboardPanel.size.width, height: ClipboardPanel.size.height)
        .onAppear { isSearching = true }
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($isSearching)
                Menu {
                    Button("Clear Clipboard, Keep Pinned", role: .destructive) { model.clear() }
                    Divider()
                    Button("Settings…") { model.openSettings() }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .menuStyle(.button)
                .buttonStyle(IconButtonStyle())
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("More")
            }
            .font(.system(size: 15))
            .padding(.leading, 6)

            TabBar(model: model)
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 4), count: model.columns), spacing: 4) {
                    ForEach(Array(model.entries.enumerated()), id: \.element.id) { index, entry in
                        VStack(spacing: 0) {
                            EntryView(
                                entry: entry, model: model, number: model.showsNumbers && index < 9 ? index + 1 : nil)
                            if index + 1 == model.latestCount, index + 1 < model.entries.count {
                                Divider().padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 6)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, Self.fade)
                .padding(.bottom, 10)
            }
            // Each tab starts at its top.
            .id(model.shownTab)
            // Rows dissolve into the header instead of being cut off by it.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.fade)
                    Color.black
                }
            }
            .onChange(of: model.scrollTarget) { _, target in
                if let target { scroll.scrollTo(target) }
            }
        }
        .overlay {
            if model.hasLoaded, model.entries.isEmpty { emptyState }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Text(emptyMessage).foregroundStyle(.secondary)
            if model.failed, model.shownTab == .screenshots {
                Button("Allow in System Settings…") {
                    model.close()
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
                }
            }
        }
    }

    private var emptyMessage: String {
        switch (model.shownTab, model.failed) {
        case (.all, true), (.clipboard, true): "Couldn’t read the history"
        case (.screenshots, true): "Lately can’t see your screenshots folder"
        case (.wispr, true): "Couldn’t read Wispr Flow’s history"
        case (_, false) where !model.query.isEmpty: "No matches"
        case (.all, false): "Nothing here yet"
        case (.clipboard, false): "Nothing copied yet"
        case (.screenshots, false): "No screenshots yet"
        case (.wispr, false): "No dictations yet"
        }
    }

    private var permission: some View {
        HStack {
            Text("Choosing an item only copies it").foregroundStyle(.secondary)
            Spacer()
            Button("Turn On Pasting…") {
                model.close()
                Keyboard.requestPastePermission()
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Divider() }
    }
}

private struct TabBar: View {
    let model: PanelModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.tabs, id: \.self) { tab in
                Button { model.tab = tab } label: {
                    HStack(spacing: 6) {
                        if tab != .all { icon(of: tab).frame(width: 18, height: 18) }
                        Text(title(of: tab)).fixedSize()
                    }
                }
                .buttonStyle(TabStyle(isSelected: model.tab == tab))
                .frame(width: tab == .all ? 44 : nil)
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: .rect(cornerRadius: 12))
    }

    private func title(of tab: PanelModel.Tab) -> String {
        switch tab {
        case .all: "All"
        case .clipboard: "Clipboard"
        case .screenshots: "Screenshots"
        case .wispr: "Wispr Flow"
        }
    }

    @ViewBuilder private func icon(of tab: PanelModel.Tab) -> some View {
        switch tab {
        case .all: EmptyView()
        case .clipboard: Image(nsImage: NSApp.applicationIconImage).resizable()
        case .screenshots: AppIcon(bundleIdentifier: Screenshots.bundleIdentifier)
        case .wispr: AppIcon(bundleIdentifier: WisprFlow.bundleIdentifier)
        }
    }

    private struct TabStyle: ButtonStyle {
        let isSelected: Bool
        @State private var isHovering = false

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isSelected || isHovering ? .primary : .secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(.primary.opacity(isSelected ? 0.18 : isHovering ? 0.07 : 0), in: .rect(cornerRadius: 9))
                .contentShape(.rect)
                .onHover { isHovering = $0 }
        }
    }
}

/// Lights up under the mouse and dips when pressed.
struct IconButtonStyle: ButtonStyle {
    var hoverColor = Color.primary
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(isHovering ? hoverColor : .secondary)
            .frame(width: 26, height: 24)
            .background(hoverColor.opacity(isHovering ? 0.14 : 0), in: .rect(cornerRadius: 6))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .contentShape(.rect)
            .onHover { isHovering = $0 }
    }
}
