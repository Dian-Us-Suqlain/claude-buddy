import Cocoa

// MARK: - The mascot in the menu bar

enum MenuBarMascot {
    /// Same proportions as the Touch Bar's Control Strip mascot (46 × 30).
    static let size = NSSize(width: 34, height: 22)

    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// The colour space of the screen a window is on (sRGB when unknown).
    static func space(of window: NSWindow?) -> CGColorSpace {
        (window?.screen ?? NSScreen.main)?.colorSpace?.cgColorSpace ?? sRGB
    }

    /// The pixel layout the window server uses itself (BGRA, premultiplied), so an image in it, in the screen's
    /// colour space, is shown as it is. Any other layout is converted on every frame (most of the idle CPU before).
    static let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    /// Renders one frame as a bitmap at `scale` (2 on Retina), for a layer's contents. Setting a
    /// layer's contents is much cheaper than redrawing a view every frame.
    static func cgImage(_ scene: Scene, scale: CGFloat, size: NSSize = MenuBarMascot.size, space: CGColorSpace = sRGB) -> CGImage? {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space, bitmapInfo: bitmapInfo) else { return nil }
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: scale, y: -scale)       // the renderer draws top-down, like a flipped view
        Renderer.draw(c, bounds: CGRect(origin: .zero, size: size), scene: scene, compact: true)
        return c.makeImage()
    }

    /// The mascot as an image (kept in colour, not a template image, like on the Touch Bar).
    static func image(_ scene: Scene) -> NSImage {
        let img = NSImage(size: size, flipped: true) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            Renderer.draw(c, bounds: r, scene: scene, compact: true)
            return true
        }
        img.isTemplate = false
        return img
    }

    /// The still mascot (the menu bar icon when the animation is off, and the Details tab icon).
    static func still() -> NSImage {
        NSImage(size: NSSize(width: 26, height: 18), flipped: true) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            Renderer.draw(c, bounds: r, scene: Scene(mood: .idle, t: 0, title: "", subtitle: ""), compact: true)
            return true
        }
    }
}

/// The animated mascot in the menu bar: a plain layer on the status item's button whose contents
/// are swapped each frame. Giving the button a new image instead makes macOS redraw the button and
/// re-snapshot it for the menu bars of other Spaces and displays every time (about 16 ms each,
/// measured on an M2 Air: 13% CPU at 10 fps). Those copies are refreshed every few seconds instead.
/// Keeps the last frame, and hands it back while the next one would look the same.
final class MascotFrames {
    private var last: (key: Renderer.FrameKey, size: NSSize, scale: CGFloat, space: CGColorSpace, image: CGImage)?
    private(set) var drawn = 0   // frames actually drawn (for the checks)

    func image(_ scene: Scene, scale: CGFloat, size: NSSize, space: CGColorSpace) -> CGImage? {
        let key = Renderer.frameKey(scene, compact: true, pixelsPerUnit: size.height * scale / Renderer.unitsHigh)
        if let l = last, l.key == key, l.size == size, l.scale == scale, CFEqual(l.space, space) { return l.image }
        guard let img = MenuBarMascot.cgImage(scene, scale: scale, size: size, space: space) else { return nil }
        drawn += 1
        last = (key, size, scale, space, img)
        return img
    }
}

final class MenuBarAnimator {
    private let layer = CALayer()
    private let frames = MascotFrames()
    private var lastSnapshot = 0.0
    private weak var button: NSStatusBarButton?

    func attach(to button: NSStatusBarButton) {
        self.button = button
        button.wantsLayer = true
        button.image = nil
        layer.contentsGravity = .resizeAspect
        layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]   // no implicit fades
        if layer.superlayer !== button.layer { button.layer?.addSublayer(layer) }
        layout()
    }

    func detach() {
        layer.removeFromSuperlayer()
        button = nil
    }

    var attached: Bool { layer.superlayer != nil }

    private func layout() {
        guard let b = button?.bounds else { return }
        let s = MenuBarMascot.size
        layer.frame = CGRect(x: floor((b.width - s.width) / 2), y: floor((b.height - s.height) / 2), width: s.width, height: s.height)
    }

    func show(_ scene: Scene) {
        guard let button else { return }
        let scale = button.window?.backingScaleFactor ?? 2
        if layer.contentsScale != scale { layer.contentsScale = scale }
        if layer.frame.size != MenuBarMascot.size || layer.frame.maxX > button.bounds.width { layout() }
        let img = frames.image(scene, scale: scale, size: MenuBarMascot.size, space: MenuBarMascot.space(of: button.window))
        if (layer.contents as AnyObject?) !== img { layer.contents = img }
        // Keep the menu bar copies on other Spaces and displays roughly current.
        let now = CACurrentMediaTime()
        if now - lastSnapshot > 3 {
            lastSnapshot = now
            button.needsDisplay = true
        }
    }
}
