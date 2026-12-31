// Draws the disk image's background: swift Scripts/make-dmg-background.swift build/dmg.tiff
import AppKit

let size = NSSize(width: 560, height: 360)

func draw(scale: CGFloat) -> NSBitmapImageRep {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)

    // Finder writes the icon names in black or white to suit the Mac's appearance, so this has to work under both.
    NSGradient(
        starting: NSColor(srgbRed: 0.45, green: 0.62, blue: 0.95, alpha: 1),
        ending: NSColor(srgbRed: 0.62, green: 0.78, blue: 1, alpha: 1))!
        .draw(in: NSRect(origin: .zero, size: size), angle: 90)

    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 252, y: 190))
    arrow.line(to: NSPoint(x: 308, y: 190))
    arrow.move(to: NSPoint(x: 290, y: 208))
    arrow.line(to: NSPoint(x: 308, y: 190))
    arrow.line(to: NSPoint(x: 290, y: 172))
    arrow.lineWidth = 7
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor.white.setStroke()
    arrow.stroke()
    return bitmap
}

let image = NSImage(size: size)
image.addRepresentation(draw(scale: 1))
image.addRepresentation(draw(scale: 2))
try image.tiffRepresentation!.write(to: URL(filePath: CommandLine.arguments[1]))
