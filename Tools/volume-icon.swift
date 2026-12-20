// Draws the icon of the mounted .dmg: the app icon with a silver eject badge in its corner.
//
//   swift Tools/volume-icon.swift Resources/AppIcon.icns build/VolumeIcon.icns
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let appIcon = NSImage(contentsOfFile: args[1]) else {
    print("Usage: swift Tools/volume-icon.swift <AppIcon.icns> <out.icns>")
    exit(1)
}
let out = URL(fileURLWithPath: args[2])

/// ⏏: a triangle over a bar.
func eject(in r: NSRect, color: NSColor) {
    color.setFill()
    let barH = r.height * 0.2, gap = r.height * 0.12
    let tri = NSBezierPath()
    tri.move(to: NSPoint(x: r.midX, y: r.maxY))
    tri.line(to: NSPoint(x: r.maxX, y: r.minY + barH + gap))
    tri.line(to: NSPoint(x: r.minX, y: r.minY + barH + gap))
    tri.close()
    tri.fill()
    NSBezierPath(roundedRect: NSRect(x: r.minX, y: r.minY, width: r.width, height: barH),
                 xRadius: barH * 0.3, yRadius: barH * 0.3).fill()
}

/// Drawn in a 256-point square, then scaled to each size.
func draw(scale k: CGFloat) {
    appIcon.draw(in: NSRect(x: 18, y: 18, width: 220, height: 220).scaled(k))

    let b = NSRect(x: 150, y: 10, width: 96, height: 96).scaled(k)
    let radius = b.width * 0.26
    let body = NSBezierPath(roundedRect: b, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowBlurRadius = 7 * k
    shadow.shadowOffset = NSSize(width: 0, height: -3 * k)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.set()
    NSGradient(colors: [NSColor(white: 0.97, alpha: 1), NSColor(white: 0.78, alpha: 1)])!.draw(in: body, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    NSColor(white: 0, alpha: 0.16).setStroke()
    body.lineWidth = max(1, k)
    body.stroke()
    let inset = 2.5 * k
    let inner = NSBezierPath(roundedRect: b.insetBy(dx: inset, dy: inset), xRadius: radius - inset, yRadius: radius - inset)
    NSColor(white: 1, alpha: 0.7).setStroke()
    inner.lineWidth = max(1, k)
    inner.stroke()
    eject(in: NSRect(x: b.midX - b.width * 0.25, y: b.midY - b.height * 0.23, width: b.width * 0.5, height: b.height * 0.46),
          color: NSColor(white: 0.42, alpha: 1))
}

extension NSRect {
    func scaled(_ k: CGFloat) -> NSRect { NSRect(x: minX * k, y: minY * k, width: width * k, height: height * k) }
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("VolumeIcon-\(getpid()).iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for retina in [false, true] {
        let px = points * (retina ? 2 : 1)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(scale: CGFloat(px) / 256)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)\(retina ? "@2x" : "").png"
        try! rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", out.path]
try! iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
exit(iconutil.terminationStatus)
