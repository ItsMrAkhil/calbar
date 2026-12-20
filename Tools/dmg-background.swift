// Draws the background of the .dmg window: a title and an arrow from the app to Applications.
// Writes <out>.png at 1x and <out>@2x.png.
//
//   swift Tools/dmg-background.swift build/dmg-background
//
// The layout matches Tools/dmg-settings.py: 660 × 340 inside the window, 128-point icons centred at
// (170, 200) and (490, 200).
import AppKit

let size = NSSize(width: 660, height: 340)
let appCentre = NSPoint(x: 170, y: 200)
let appsCentre = NSPoint(x: 490, y: 200)
let blue = NSColor(srgbRed: 0.17, green: 0.39, blue: 0.90, alpha: 1)

func draw() {
    // A soft, light ground.
    NSGradient(colors: [NSColor(srgbRed: 0.975, green: 0.978, blue: 0.99, alpha: 1),
                        NSColor(srgbRed: 0.93, green: 0.945, blue: 0.975, alpha: 1)])!
        .draw(in: NSRect(origin: .zero, size: size), angle: -90)

    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, y: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                    .foregroundColor: color, .paragraphStyle: style]
        let h = (s as NSString).size(withAttributes: attrs).height
        (s as NSString).draw(in: NSRect(x: 0, y: y, width: 660, height: h), withAttributes: attrs)
    }
    text("Install Calbar", size: 22, weight: .bold, color: NSColor(white: 0.1, alpha: 1), y: 34)
    text("Drag the app onto the Applications folder", size: 13, weight: .regular, color: NSColor(white: 0.38, alpha: 1), y: 66)

    // A gentle arc from the app to Applications, with a rounded arrowhead.
    let start = NSPoint(x: appCentre.x + 86, y: appCentre.y - 4)
    let end = NSPoint(x: appsCentre.x - 92, y: appsCentre.y - 4)
    let arc = NSBezierPath()
    arc.move(to: start)
    arc.curve(to: end, controlPoint1: NSPoint(x: start.x + 50, y: start.y - 30),
              controlPoint2: NSPoint(x: end.x - 50, y: end.y - 30))
    arc.lineWidth = 4
    arc.lineCapStyle = .round
    blue.setStroke()
    arc.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: end.x - 13, y: end.y - 13))
    head.line(to: end)
    head.line(to: NSPoint(x: end.x - 15, y: end.y + 9))
    head.lineWidth = 4
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    head.stroke()
}

func render(scale: CGFloat, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    // Draw top-down, like the Finder window.
    ctx.cgContext.translateBy(x: 0, y: size.height)
    ctx.cgContext.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let out = CommandLine.arguments.dropFirst().first ?? "dmg-background"
render(scale: 1, to: out + ".png")
render(scale: 2, to: out + "@2x.png")
