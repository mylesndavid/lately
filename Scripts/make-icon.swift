// Draws the app icon: swift Scripts/make-icon.swift Resources/AppIcon.icns
import AppKit

func draw(size: CGFloat) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let context = NSGraphicsContext.current!.cgContext
    context.scaleBy(x: size / 1024, y: size / 1024)

    func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
    }
    func color(_ hex: Int) -> NSColor {
        NSColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    NSGradient(starting: color(0x2B5CF6), ending: color(0x52B6FF))!.draw(in: rounded(100, 100, 824, 824, 186), angle: 90)

    // An older copy behind the current one.
    color(0xFFFFFF).withAlphaComponent(0.4).setFill()
    rounded(392, 236, 360, 460, 52).fill()

    context.setShadow(offset: CGSize(width: 0, height: -10 * size / 1024), blur: 36 * size / 1024,
        color: NSColor.black.withAlphaComponent(0.25).cgColor)
    NSColor.white.setFill()
    rounded(290, 290, 380, 480, 56).fill()
    context.setShadow(offset: .zero, blur: 0)

    color(0x1E3A8A).setFill()
    rounded(390, 726, 180, 88, 36).fill()
    color(0xBFD6FF).setFill()
    for (index, width) in [250, 250, 160].enumerated() {
        rounded(355, 610 - CGFloat(index) * 96, CGFloat(width), 36, 18).fill()
    }
    return bitmap.representation(using: .png, properties: [:])!
}

let output = URL(filePath: CommandLine.arguments[1])
let iconset = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    try draw(size: CGFloat(points)).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try draw(size: CGFloat(points * 2)).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let iconutil = try Process.run(
    URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", output.path])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
