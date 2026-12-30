import AppKit
import ApplicationServices

/// Where the person is typing, in screen coordinates.
enum InsertionPoint {
    /// The text cursor when the app in front reports one, otherwise the mouse.
    static func current() -> NSRect {
        caret() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
    }

    private static func caret() -> NSRect? {
        let system = AXUIElementCreateSystemWide()
        // An app that is busy must not hold up the panel.
        AXUIElementSetMessagingTimeout(system, 0.15)

        guard let focused = attribute(kAXFocusedUIElementAttribute, of: system),
            CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.15)

        guard let range = attribute(kAXSelectedTextRangeAttribute, of: element) else { return nil }
        var value: CFTypeRef?
        AXUIElementCopyParameterizedAttributeValue(
            element, kAXBoundsForRangeParameterizedAttribute as CFString, range, &value)
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }

        var bounds = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &bounds), bounds.height > 0,
            let primary = NSScreen.screens.first
        else { return nil }

        // Accessibility counts down from the top of the primary display, AppKit up from its bottom.
        bounds.origin.y = primary.frame.maxY - bounds.maxY
        // Some apps answer with a position far outside any display.
        return NSScreen.screens.contains { $0.frame.intersects(bounds.insetBy(dx: -1, dy: 0)) } ? bounds : nil
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value
    }
}
