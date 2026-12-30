import AppKit

func ink(_ n: Int) -> NSColor {
    NSColor(
        srgbRed: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
}
func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: .init(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func paint(_ p: NSBezierPath, _ a: Int, _ b: Int) {
    NSGradient(starting: ink(a), ending: ink(b))!.draw(in: p, angle: 80)
}
func draw() {
    let body = rect(92, 92, 840, 840, 200)
    NSGraphicsContext.saveGraphicsState()
    let shade = NSShadow()
    shade.shadowColor = NSColor.black.withAlphaComponent(0.33)
    shade.shadowBlurRadius = 17
    shade.shadowOffset = .init(width: 0, height: -11)
    shade.set()
    ink(0x0A3548).setFill()
    body.fill()
    NSGraphicsContext.restoreGraphicsState()
    paint(body, 0x093A51, 0x0BA091)
    let cloud = NSBezierPath()
    cloud.move(to: .init(x: 337, y: 424))
    cloud.curve(
        to: .init(x: 339, y: 671), controlPoint1: .init(x: 167, y: 424), controlPoint2: .init(x: 168, y: 656))
    cloud.curve(
        to: .init(x: 682, y: 635), controlPoint1: .init(x: 393, y: 846), controlPoint2: .init(x: 655, y: 840))
    cloud.curve(
        to: .init(x: 692, y: 424), controlPoint1: .init(x: 830, y: 628), controlPoint2: .init(x: 828, y: 424))
    cloud.close()
    paint(cloud, 0xB7F0EC, 0xFFFFFF)
    let drive = rect(226, 247, 572, 131, 60)
    paint(drive, 0x9BD4D9, 0xF5FFFF)
    ink(0x10475A).setFill()
    rect(277, 292, 296, 40, 20).fill()
    ink(0x109A83).setFill()
    rect(659, 284, 56, 56, 28).fill()
    let tick = NSBezierPath()
    tick.move(to: .init(x: 420, y: 593))
    tick.line(to: .init(x: 484, y: 533))
    tick.line(to: .init(x: 603, y: 660))
    tick.lineWidth = 48
    tick.lineCapStyle = .round
    tick.lineJoinStyle = .round
    ink(0x086659).setStroke()
    tick.stroke()
}
let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let n = size * scale
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
            bitsPerPixel: 0)!
        let c = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = c
        c.cgContext.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
        draw()
        c.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
    }
}
