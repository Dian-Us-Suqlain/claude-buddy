import Cocoa

// Draws Claude Buddy's app icon and writes assets/AppIcon.icns. Run it only when the mascot or the icon's design
// changes:   tools/make-icon.sh
// Built like the checks: with every file in Sources/ except main.swift, so the mascot is drawn by the app's own Renderer.
// The standard macOS shape on Apple's 1024 grid: an 824 px rounded square (radius 185), centred, with a soft shadow.

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/AppIcon.iconset")
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ v: Int) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

func icon(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    let c = ctx.cgContext
    let k = CGFloat(pixels) / 1024
    c.scaleBy(x: k, y: k)

    // Body: rounded square with a soft shadow, a warm apricot cream (warmer than Anthropic's neutral ivory, so it
    // doesn't read as their colours).
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
    c.addPath(shape)
    c.setFillColor(rgb(0xF5E0C6))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape)
    c.clip()
    let gradient = CGGradient(colorsSpace: sRGB, colors: [rgb(0xFFF5E8), rgb(0xF5E0C6)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // A faint inner edge, so the light icon doesn't melt into a white window or Dock.
    c.addPath(CGPath(roundedRect: body.insetBy(dx: 1, dy: 1), cornerWidth: 184, cornerHeight: 184, transform: nil))
    c.setStrokeColor(CGColor(gray: 0, alpha: 0.06))
    c.setLineWidth(2)
    c.strokePath()
    // A soft floor shadow under the feet.
    c.saveGState()
    c.translateBy(x: 512, y: 296)
    c.scaleBy(x: 1, y: 0.16)
    let floor = CGGradient(colorsSpace: sRGB, colors: [CGColor(gray: 0, alpha: 0.22), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1])!
    c.drawRadialGradient(floor, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 250, options: [])
    c.restoreGState()
    c.restoreGState()

    // The idle mascot (107 x 86 units, y down), 5.3 px per unit, centred, feet at y = 300. Leaves room for macOS 26+
    // enlarging the art inside its mask.
    let s: CGFloat = 5.3
    c.saveGState()
    c.translateBy(x: 512 - 53.5 * s, y: 300 + 86 * s)
    c.scaleBy(x: s, y: -s)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    Renderer.drawMascot(c, Pose())
    NSGraphicsContext.restoreGraphicsState()
    c.restoreGState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    try! icon(pixels: size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try! icon(pixels: size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
print("Wrote \(out.path)")
