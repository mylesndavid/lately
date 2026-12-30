import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Takes the keyboard without activating the app, so the text field underneath stays ready for the paste.
final class ClipboardPanel: NSPanel {
    static let size = NSSize(width: 400, height: 500)

    private let model: PanelModel

    init(model: PanelModel) {
        self.model = model
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // The app never becomes active, and tooltips are off for inactive apps.
        allowsToolTipsWhenApplicationIsInactive = true
        contentView = Self.background(containing: NSHostingView(rootView: PanelView(model: model)))
    }

    override var canBecomeKey: Bool { true }

    /// Clicking anywhere else dismisses it.
    override func resignKey() {
        super.resignKey()
        close()
    }

    // MARK: Position

    func open(at anchor: NSRect) {
        setFrameOrigin(origin(for: anchor))
        makeKeyAndOrderFront(nil)
    }

    /// Below the text cursor, or above it when there is no room, and always fully on screen.
    private func origin(for anchor: NSRect) -> NSPoint {
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
        guard let area = screen?.visibleFrame.insetBy(dx: 8, dy: 8) else { return anchor.origin }
        let gap: CGFloat = 8
        var y = anchor.minY - gap - frame.height
        if y < area.minY { y = anchor.maxY + gap }
        return NSPoint(
            x: min(max(anchor.minX, area.minX), area.maxX - frame.width),
            y: min(max(y, area.minY), area.maxY - frame.height))
    }

    // MARK: Keyboard

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .flagsChanged:
            model.showsNumbers = event.modifierFlags.contains(.command)
        case .keyDown where handle(event):
            return
        default:
            break
        }
        super.sendEvent(event)
    }

    private func handle(_ event: NSEvent) -> Bool {
        // Return and the arrows belong to the input method while it is composing, as in Japanese.
        if let editor = firstResponder as? NSTextView, editor.hasMarkedText() { return false }

        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch (Int(event.keyCode), modifiers) {
        case (kVK_DownArrow, []): model.moveSelection(by: model.columns)
        case (kVK_UpArrow, []): model.moveSelection(by: -model.columns)
        case (kVK_RightArrow, []) where model.columns > 1 && model.query.isEmpty: model.moveSelection(by: 1)
        case (kVK_LeftArrow, []) where model.columns > 1 && model.query.isEmpty: model.moveSelection(by: -1)
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): model.performOnSelected(model.primaryAction)
        case (kVK_Return, .command): model.performOnSelected(model.secondaryAction)
        case (kVK_Return, .shift):
            model.performOnSelected(Action(pastes: model.primaryAction.pastes, asPlainText: true))
        case (kVK_Tab, []): model.moveTab(by: 1)
        case (kVK_Tab, .shift): model.moveTab(by: -1)
        case (kVK_Escape, _): model.query.isEmpty ? close() : (model.query = "")
        case (kVK_Delete, .command) where model.query.isEmpty: model.deleteSelected()
        default:
            guard modifiers == .command, let key = event.charactersIgnoringModifiers else { return false }
            if let number = Int(key), number > 0 {
                model.choose(number: number)
            } else if key == "c", (firstResponder as? NSTextView)?.selectedRange().length ?? 0 == 0 {
                model.performOnSelected(Action(pastes: false))
            } else if key == "p" {
                model.togglePinOnSelected()
            } else if key == "," {
                model.openSettings()
            } else {
                return false
            }
        }
        return true
    }

    // MARK: Material

    private static func background(containing content: NSView) -> NSView {
        let radius: CGFloat = 20
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            // Clear glass turns grey over dark windows in light mode. This keeps small text readable over anything.
            glass.tintColor = .windowBackgroundColor.withAlphaComponent(0.7)
            glass.contentView = content
            // With focus, macOS draws the window's outline around the glass view's square frame.
            let clip = NSView()
            clip.wantsLayer = true
            clip.layer?.cornerRadius = radius
            clip.layer?.masksToBounds = true
            glass.frame = clip.bounds
            glass.autoresizingMask = [.width, .height]
            clip.addSubview(glass)
            return clip
        }
        let blur = NSVisualEffectView()
        blur.material = .popover
        blur.state = .active
        blur.maskImage = roundedMask(radius: radius)
        content.frame = blur.bounds
        content.autoresizingMask = [.width, .height]
        blur.addSubview(content)
        return blur
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) {
            NSBezierPath(roundedRect: $0, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
