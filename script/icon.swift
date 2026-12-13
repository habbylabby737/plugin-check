import AppKit

/// Draw all icon sizes from the same vector geometry.
func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ span: CGFloat, _ corner: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: span, height: span), xRadius: corner, yRadius: corner)
}
func shade(_ path: NSBezierPath, _ colors: [NSColor], angle: CGFloat = -63) {
    NSGradient(colors: colors)!.draw(in: path, angle: angle)
}
func render(_ pixels: Int) -> Data {
    let image = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let canvas = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.current = canvas
    let ctx = canvas.cgContext
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let base = rounded(90, 90, 844, 194)
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -CGFloat(pixels) * 0.018), blur: CGFloat(pixels) * 0.035,
        color: color(0x101231, 0.32).cgColor)
    color(0x292667).setFill()
    base.fill()
    ctx.restoreGState()
    shade(base, [color(0x8477FA), color(0x4335B8), color(0x1D1C58), color(0x111734)])
    ctx.saveGState()
    base.addClip()
    let wash = NSGradient(starting: color(0x2CE4D0, 0.47), ending: color(0x18B7BF, 0.0))!
    wash.draw(
        fromCenter: NSPoint(x: 900, y: 50), radius: 0, toCenter: NSPoint(x: 900, y: 50), radius: 520,
        options: [])
    color(0xFFFFFF, 0.20).setStroke()
    let rim = rounded(98, 98, 828, 187)
    rim.lineWidth = 7
    rim.stroke()
    ctx.restoreGState()
    let pieces: [(CGFloat, CGFloat, Int, Int)] = [
        (221, 539, 0xFFFFFF, 0xE1E4FF), (539, 539, 0xCEC7FF, 0x8D80F4), (221, 221, 0xD2CCFF, 0x9188F4),
    ]
    for (x, y, top, bottom) in pieces {
        let tile = rounded(x, y, 264, 66)
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -CGFloat(pixels) * 0.013), blur: CGFloat(pixels) * 0.024,
            color: color(0x0D073F, 0.42).cgColor)
        color(bottom).setFill()
        tile.fill()
        ctx.restoreGState()
        shade(tile, [color(top), color(bottom)])
        color(0xFFFFFF, 0.35).setStroke()
        let border = rounded(x + 3, y + 3, 258, 64)
        border.lineWidth = 5
        border.stroke()
    }
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: 563, y: 363))
    tick.line(to: NSPoint(x: 654, y: 272))
    tick.line(to: NSPoint(x: 816, y: 460))
    tick.lineWidth = pixels <= 32 ? 88 : 77
    tick.lineCapStyle = .round
    tick.lineJoinStyle = .round
    ctx.setShadow(
        offset: CGSize(width: 0, height: -CGFloat(pixels) * 0.01), blur: CGFloat(pixels) * 0.018,
        color: color(0x082049, 0.42).cgColor)
    color(0x65F5CA).setStroke()
    tick.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return image.representation(using: .png, properties: [:])!
}
let dest = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try render(size * scale).write(to: dest.appendingPathComponent(name))
    }
}
