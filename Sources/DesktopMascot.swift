import Cocoa

// MARK: - The floating desktop mascot

/// A clear, borderless panel that floats above other windows, on every Space, and never takes focus.
final class DesktopMascotPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        applyFloating(overFullScreen: Settings.overFullScreen)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// `.statusBar` + `.fullScreenAuxiliary` is what lets it draw over full-screen apps.
    func applyFloating(overFullScreen: Bool) {
        level = overFullScreen ? .statusBar : .floating
        var b: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if overFullScreen { b.insert(.fullScreenAuxiliary) }
        collectionBehavior = b
    }
}

/// Where things sit inside the desktop mascot's window (flipped view coordinates).
struct DesktopLayout: Equatable {
    var window: CGSize
    var mascot: CGRect      // the box the renderer draws into
    var label: CGRect?      // the status pill's slot
    static let hopRoom: CGFloat = 10

    init(size: Settings.Size, label showLabel: Bool) {
        let h = size.mascotHeight
        let mw = ceil(h * 1.6)
        let w = showLabel ? max(mw, 230) : mw + 8
        mascot = CGRect(x: floor((w - mw) / 2), y: Self.hopRoom, width: mw, height: h)
        if showLabel {
            label = CGRect(x: 0, y: mascot.maxY + 2, width: w, height: 34)
            window = CGSize(width: w, height: mascot.maxY + 38)
        } else {
            label = nil
            window = CGSize(width: w, height: mascot.maxY + 2)
        }
    }

    /// The part of the mascot box that is really mascot (body, arms, legs), for clicks and hovering.
    var body: CGRect {
        let s0 = mascot.height / 110
        let x0 = mascot.minX + 2 + 10 * s0
        return CGRect(x: x0 - 4, y: mascot.minY + 8 * s0, width: 111 * s0 + 8, height: mascot.height - 8 * s0)
    }
}

/// The status text under the desktop mascot. Its own view, so it is only redrawn when the text changes.
final class StatusPillView: NSView {
    private(set) var text: (String, String) = ("", "")
    static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let subFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Sizes itself to the text and centres itself in `slot` (flipped coordinates of the parent).
    func update(_ t: (String, String), slot: CGRect) {
        
        text = t
        let tw = DetailsRenderer.width(t.0, Self.titleFont), sw = DetailsRenderer.width(t.1, Self.subFont)
        let w = min(slot.width, ceil(max(tw, sw)) + 20)
        let h: CGFloat = t.1.isEmpty ? 20 : slot.height
        frame = CGRect(x: slot.midX - w / 2, y: slot.minY, width: w, height: h)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let p = bounds
        NSColor(white: 0.08, alpha: 0.78).setFill()
        NSBezierPath(roundedRect: p, xRadius: 9, yRadius: 9).fill()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: text.0, attributes: [.font: Self.titleFont, .foregroundColor: NSColor.white, .paragraphStyle: para])
            .draw(with: NSRect(x: 8, y: 3, width: p.width - 16, height: 16), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        if !text.1.isEmpty {
            NSAttributedString(string: text.1, attributes: [.font: Self.subFont, .foregroundColor: NSColor(white: 1, alpha: 0.7), .paragraphStyle: para])
                .draw(with: NSRect(x: 8, y: 18, width: p.width - 16, height: 14), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }
}

final class DesktopMascotView: NSView {
    let model: StatusModel
    var geometry = DesktopLayout(size: .medium, label: true) { didSet { pill.isHidden = geometry.label == nil; refreshPill(force: true) } }
    var hovering = false { didSet { if hovering != oldValue { setNeedsDisplay(moreButton.insetBy(dx: -2, dy: -2)) } } }
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?
    var onMoved: (() -> Void)?
    private(set) var dragging = false
    /// The mouse button is down on the mascot (a click or drag in progress).
    var pressed: Bool { downAt != nil }
    private var downAt: NSPoint?
    private var downOrigin: NSPoint = .zero
    private var hopStart: Double = -10
    let pill = StatusPillView()
    /// The mascot itself: a layer whose contents are replaced each frame (cheaper than redrawing the view).
    let mascotLayer = CALayer()
    let frames = MascotFrames()

    init(model: StatusModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        mascotLayer.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull()]   // no implicit fades
        addSubview(pill)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func hop() { hopStart = CACurrentMediaTime() }
    /// The small "⋯" that appears on hover and opens the pop-out panel.
    var moreButton: CGRect {
        let b = geometry.body
        return CGRect(x: b.maxX - 6, y: b.minY - 4, width: 18, height: 18)
    }

    /// Mouse-sensitive parts, in view coordinates.
    func hitRects() -> [CGRect] {
        var r = [geometry.body, moreButton]
        if !pill.isHidden { r.append(pill.frame) }
        return r
    }

    /// One animation frame: a new image for the mascot, and the pill redrawn only if its text changed.
    func frameTick() {
        if mascotLayer.superlayer == nil { layer?.insertSublayer(mascotLayer, at: 0) }
        let scale = window?.backingScaleFactor ?? 2
        let m = geometry.mascot
        // The layer is unflipped: y counts up from the bottom of the view.
        let frame = CGRect(x: m.minX, y: bounds.height - m.maxY - hopOffset, width: m.width, height: m.height)
        if mascotLayer.frame != frame { mascotLayer.frame = frame }
        if mascotLayer.contentsScale != scale { mascotLayer.contentsScale = scale }
        let img = frames.image(model.scene(), scale: scale, size: m.size, space: MenuBarMascot.space(of: window))
        if (mascotLayer.contents as AnyObject?) !== img { mascotLayer.contents = img }
        refreshPill()
    }

    private func refreshPill(force: Bool = false) {
        guard let slot = geometry.label else { return }
        let s = model.scene()
        let t = (s.title, s.subtitle)
        if force || t != pill.text { pill.update(t, slot: slot) }
    }

    private var hopOffset: CGFloat {
        let t = CACurrentMediaTime() - hopStart
        guard t >= 0, t < 0.7 else { return 0 }
        return -abs(sin(t / 0.35 * .pi)) * 8    // two quick hops
    }

    /// Only the "⋯" button: the mascot is `mascotLayer`, the status text is `pill`.
    override func draw(_ dirtyRect: NSRect) {
        if hovering && !dragging {
            let b = moreButton
            NSColor(white: 0.08, alpha: 0.78).setFill()
            NSBezierPath(ovalIn: b).fill()
            NSColor.white.setFill()
            for i in -1...1 { NSBezierPath(ovalIn: CGRect(x: b.midX - 1.5 + CGFloat(i) * 4.5, y: b.midY - 1.5, width: 3, height: 3)).fill() }
        }
    }

    // MARK: Mouse: click, drag, right-click

    override func mouseDown(with e: NSEvent) {
        downAt = NSEvent.mouseLocation
        downOrigin = window?.frame.origin ?? .zero
        dragging = false
    }

    override func mouseDragged(with e: NSEvent) {
        guard let start = downAt, let w = window else { return }
        let p = NSEvent.mouseLocation
        if !dragging, hypot(p.x - start.x, p.y - start.y) < 3 { return }   // a wobble is still a click
        if !dragging { setNeedsDisplay(moreButton.insetBy(dx: -2, dy: -2)) }   // hide the "⋯" while moving
        dragging = true
        w.setFrameOrigin(NSPoint(x: downOrigin.x + p.x - start.x, y: downOrigin.y + p.y - start.y))
    }

    override func mouseUp(with e: NSEvent) {
        defer { downAt = nil; dragging = false }
        if dragging { onMoved?(); return }
        if e.modifierFlags.contains(.control) || moreButton.contains(convert(e.locationInWindow, from: nil)) {
            onMenu?()
        } else {
            onClick?()
        }
    }

    override func rightMouseDown(with e: NSEvent) { onMenu?() }
}

/// Shows, hides, places and animates the desktop mascot.
final class DesktopMascot {
    let model: StatusModel
    let panel = DesktopMascotPanel()
    let view: DesktopMascotView
    private(set) var shown = false
    var onClick: (() -> Void)?
    var onMenu: (() -> Void)?
    /// The mouse has rested on the mascot (true) or left it (false).
    var onHover: ((Bool) -> Void)?
    private var hoverSince: Double?
    private var hoverFired = false
    /// Mouse moves anywhere on screen, so the window starts taking clicks the moment the pointer
    /// reaches the mascot (the frame timer alone can be a frame late). Only while it is shown.
    private var moveMonitor: Any?

    init(model: StatusModel) {
        self.model = model
        view = DesktopMascotView(model: model)
        panel.contentView = view
        view.onClick = { [weak self] in self?.onClick?() }
        view.onMenu = { [weak self] in self?.onMenu?() }
        view.onMoved = { [weak self] in self?.savePosition() }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.shown == true { self?.place() }
        }
    }

    /// The mascot's own area on screen (what the pop-out panel sits next to).
    var anchor: CGRect {
        let b = view.geometry.body, f = panel.frame
        return CGRect(x: f.minX + b.minX, y: f.maxY - b.maxY, width: b.width, height: b.height)
    }

    func show() {
        guard !shown else { return }
        shown = true
        applySettings()
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        moveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in self?.trackMouse() }
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
    }

    func hide() {
        guard shown else { return }
        shown = false
        if let m = moveMonitor { NSEvent.removeMonitor(m); moveMonitor = nil }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; panel.animator().alphaValue = 0 }) { [weak self] in
            if self?.shown == false { self?.panel.orderOut(nil) }
        }
        setHover(false)
    }

    func applySettings() {
        panel.applyFloating(overFullScreen: Settings.overFullScreen)
        let geo = DesktopLayout(size: Settings.desktopSize, label: Settings.showStateLabel)
        if geo != view.geometry {
            view.geometry = geo
            place()
        } else if !panel.isVisible || panel.frame.size != geo.window {
            place()
        }
    }

    func resetPosition() {
        Settings.resetDesktopOrigins()
        place()
    }

    private static func displayId(_ s: NSScreen) -> String {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.stringValue ?? "main"
    }

    /// Back where it was on this display, or bottom-right above the Dock.
    func place() {
        let size = view.geometry.window
        let screens = NSScreen.screens
        guard let main = NSScreen.main ?? screens.first else { return }
        let lastDisplay = Settings.store.string(forKey: "desktopDisplay")
        let screen = screens.first { Self.displayId($0) == lastDisplay } ?? main
        let saved = Settings.desktopOrigin(display: Self.displayId(screen))
        let origin = Placement.desktopOrigin(saved: saved, size: size, screens: screens.map(\.visibleFrame), main: screen.visibleFrame)
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        view.frame = CGRect(origin: .zero, size: size)
    }

    private func savePosition() {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        let id = Self.displayId(screen)
        Settings.setDesktopOrigin(panel.frame.origin, display: id)
        Settings.store.set(id, forKey: "desktopDisplay")
    }

    /// Called every frame while shown: redraw, let clicks through the clear parts, notice hovering.
    func tick() {
        guard shown else { return }
        view.frameTick()
        trackMouse()
    }

    /// Lets clicks through the clear parts of the window, and notices hovering.
    private func trackMouse() {
        guard shown else { return }
        let p = NSEvent.mouseLocation, f = panel.frame
        let local = CGPoint(x: p.x - f.minX, y: f.maxY - p.y)   // flipped view coordinates
        // While pressed, keep taking the mouse even if it has run ahead of the window, or the drag would be lost.
        let inside = view.pressed || view.hitRects().contains { $0.contains(local) }
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        setHover(inside)
    }

    private func setHover(_ inside: Bool) {
        view.hovering = inside
        let now = CACurrentMediaTime()
        if inside {
            if hoverSince == nil { hoverSince = now }
            if !hoverFired, !view.dragging, now - (hoverSince ?? now) >= 0.6 {
                hoverFired = true
                onHover?(true)
            }
        } else if hoverSince != nil {
            hoverSince = nil
            if hoverFired { hoverFired = false; onHover?(false) }
        }
    }
}
