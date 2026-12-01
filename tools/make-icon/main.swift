import Cocoa

// Draws Claude Buddy's app icon and writes assets/AppIcon.icns. Run it only when the mascot's look changes:
//   tools/make-icon.sh
// Built like the checks: with every file in Sources/ except main.swift, so the mascot is drawn by the app's own Renderer.
// The standard macOS shape on Apple's 1024 grid: an 824 px rounded square (radius 185), centred, with a soft shadow.

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "assets/AppIcon.iconset")
try? FileManager.default.removeItem(at: out)
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func icon(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    let c = ctx.cgContext
    let k = CGFloat(pixels) / 1024
    c.scaleBy(x: k, y: k)

    // Body: rounded square with a soft shadow, a warm dark gradient.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
    c.addPath(shape)
    c.setFillColor(CGColor(srgbRed: 0.16, green: 0.12, blue: 0.10, alpha: 1))
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape)
    c.clip()
    let colours = [CGColor(srgbRed: 0.27, green: 0.20, blue: 0.17, alpha: 1), CGColor(srgbRed: 0.13, green: 0.10, blue: 0.08, alpha: 1)]
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours as CFArray, locations: [0, 1])!
    c.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    c.restoreGState()

    // The idle mascot (107 x 86 units, y down), 5 px per unit, centred a little above the middle.
    let s: CGFloat = 5
    c.saveGState()
    c.translateBy(x: 512 - 53.5 * s, y: 512 + 43 * s + 10)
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
