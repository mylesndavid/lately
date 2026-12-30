import ClipboardCore
import SwiftUI

struct PanelView: View {
    @Bindable var model: PanelModel
    @FocusState private var isSearching: Bool

    private static let fade: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            header
            list
            if !model.canPaste { permission }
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
                    Button("Clear All but Pinned", role: .destructive) { model.clear() }
                    Divider()
                    Button("Settings…") { model.openSettings() }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24, height: 24).contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(.secondary)
                .accessibilityLabel("More")
            }
            .font(.system(size: 15))

            if model.hasWispr {
                Picker("Show", selection: $model.tab) {
                    Text("Clipboard").tag(PanelModel.Tab.clipboard)
                    Text("Wispr Flow").tag(PanelModel.Tab.wispr)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(Array(model.entries.enumerated()), id: \.element.id) { index, entry in
                        EntryRow(
                            entry: entry, model: model, isSelected: entry.id == model.selection,
                            number: model.showsNumbers && index < 9 ? index + 1 : nil)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, Self.fade)
                .padding(.bottom, 8)
            }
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
            if model.hasLoaded, model.entries.isEmpty {
                Text(emptyMessage).foregroundStyle(.secondary)
            }
        }
    }

    private var emptyMessage: String {
        if model.failed { return model.tab == .wispr ? "Couldn’t read Wispr Flow’s history" : "Couldn’t read the history" }
        if !model.query.isEmpty { return "No matches" }
        return model.tab == .wispr ? "No dictations yet" : "Nothing copied yet"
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
