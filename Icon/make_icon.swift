// Draws the app icon and writes Icon/AppIcon.icns. Run: swift Icon/make_icon.swift
import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments.first!).deletingLastPathComponent()
let iconset = dir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS icon grid: 824/1024 body with a soft drop shadow.
    let inset = s * 100 / 1024
    let body = NSRect(x: inset, y: inset * 1.15, width: s - inset * 2, height: s - inset * 2)
    let path = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = s * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSColor.black.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: [NSColor(red: 0.16, green: 0.42, blue: 0.98, alpha: 1),
                        NSColor(red: 0.05, green: 0.16, blue: 0.48, alpha: 1)])!
        .draw(in: path, angle: -70)

    // A subtle tablet surface with a stroke, under the pen.
    let surface = body.insetBy(dx: body.width * 0.17, dy: body.height * 0.27).offsetBy(dx: 0, dy: -body.height * 0.08)
    NSColor.white.withAlphaComponent(0.12).setFill()
    NSBezierPath(roundedRect: surface, xRadius: s * 0.03, yRadius: s * 0.03).fill()
    let stroke = NSBezierPath()
    let strokeEnd = NSPoint(x: surface.minX + surface.width * 0.5, y: surface.minY + surface.height * 0.25)
    stroke.move(to: NSPoint(x: surface.minX + surface.width * 0.12, y: surface.minY + surface.height * 0.3))
    stroke.curve(to: strokeEnd,
                 controlPoint1: NSPoint(x: surface.minX + surface.width * 0.25, y: surface.minY + surface.height * 0.65),
                 controlPoint2: NSPoint(x: surface.minX + surface.width * 0.35, y: surface.minY + surface.height * 0.05))
    stroke.lineWidth = s * 0.022
    stroke.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.85).setStroke()
    stroke.stroke()

    // The pen: the symbol is already diagonal with its tip at the bottom-left, so it sits on the stroke's end.
    let config = NSImage.SymbolConfiguration(pointSize: s * 0.4, weight: .regular)
        .applying(.init(paletteColors: [.white]))
    if let pen = NSImage(systemSymbolName: "applepencil", accessibilityDescription: nil)?.withSymbolConfiguration(config)
        ?? NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
        let ps = pen.size
        pen.draw(in: NSRect(x: strokeEnd.x - ps.width * 0.06, y: strokeEnd.y - ps.height * 0.06,
                            width: ps.width, height: ps.height))
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try render(1024).write(to: dir.appendingPathComponent("AppIcon-1024.png"))

let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", dir.appendingPathComponent("AppIcon.icns").path]
try task.run()
task.waitUntilExit()
try FileManager.default.removeItem(at: iconset)
print("Wrote AppIcon.icns")
