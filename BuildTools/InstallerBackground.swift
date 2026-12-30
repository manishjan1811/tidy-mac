// Finder supplies the actual draggable icons and their accessible labels.
import AppKit

let canvas = NSSize(width: 680, height: 406)
func rgb(_ value: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16) / 255,
            green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
}
func render(_ scale: Int, to file: String) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width)*scale,
        pixelsHigh: Int(canvas.height)*scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = canvas
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    let box = NSRect(origin: .zero, size: canvas)
    NSGradient(starting: rgb(0x170c3f), ending: rgb(0x390e63))!.draw(in: box, angle: 125)
    func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Int, _ alpha: CGFloat) {
        let p = NSPoint(x: x, y: y)
        NSGradient(starting: rgb(color, alpha), ending: rgb(color, 0))!
            .draw(fromCenter: p, radius: 0, toCenter: p, radius: radius, options: [])
    }
    glow(106, 365, 370, 0xc62db1, 0.52)
    glow(540, 157, 330, 0x5754f0, 0.42)
    glow(165, 188, 168, 0xff5bb0, 0.23)
    func label(_ text: String, _ y: CGFloat, _ font: NSFont, _ ink: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let s = text as NSString
        let w = s.size(withAttributes: attrs).width
        s.draw(at: NSPoint(x: round((canvas.width - w)/2), y: y), withAttributes: attrs)
    }
    label("Install Tidy", 317, .systemFont(ofSize: 36, weight: .semibold), .white)
    label("Drag Tidy to the Applications folder.", 282, .systemFont(ofSize: 18), rgb(0xf1e4ff))
    // Finder icon centres are at (165, 215) and (515, 215) from the top.
    let arrow = NSBezierPath()
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 5
    arrow.move(to: NSPoint(x: 291, y: 191))
    arrow.line(to: NSPoint(x: 389, y: 191))
    arrow.move(to: NSPoint(x: 371, y: 209))
    arrow.line(to: NSPoint(x: 389, y: 191))
    arrow.line(to: NSPoint(x: 371, y: 173))
    rgb(0xffedff).setStroke()
    arrow.stroke()
    for x in [CGFloat(165), CGFloat(515)] {
        rgb(0xf8f2ff, 0.94).setFill()
        NSBezierPath(roundedRect: NSRect(x: x-80, y: 96, width: 160, height: 34),
                     xRadius: 17, yRadius: 17).fill()
    }
    label("Then eject this disk and open Tidy from Applications.", 38,
          .systemFont(ofSize: 15, weight: .medium), rgb(0xe3dbff))
    NSGraphicsContext.current?.flushGraphics()
    try rep.representation(using: .tiff, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
try render(1, to: CommandLine.arguments[1])
try render(2, to: CommandLine.arguments[2])
