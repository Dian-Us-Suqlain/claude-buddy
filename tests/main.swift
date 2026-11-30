import Cocoa

// Checks for Claude Buddy. Built by tests/run.sh together with every file in Sources/ except main.swift.
// Uses its own preferences domain and never touches ~/.claude.

var failures = 0, passes = 0
func check(_ ok: Bool, _ what: String, file: String = #file, line: Int = #line) {
    if ok { passes += 1 } else { failures += 1; print("FAIL  \(what)  (tests/main.swift:\(line))") }
}

_ = NSApplication.shared
let suite = "claudebuddy.checks.\(getpid())"
Settings.store = UserDefaults(suiteName: suite)!

// MARK: Pixels

/// Renders into a transparent bitmap with a flipped (top-left origin) context, like the app's views.
func render(width: Int, height: Int, _ draw: (CGContext) -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
    let c = ctx.cgContext
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: 1, y: -1)
    draw(c)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

struct PixelCount { var opaque = 0; var clay = 0 }
func count(_ rep: NSBitmapImageRep, in r: CGRect? = nil, outside: CGRect? = nil) -> PixelCount {
    var n = PixelCount()
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            let p = CGPoint(x: x, y: y)
            if let r, !r.contains(p) { continue }
            if let o = outside, o.contains(p) { continue }
            guard let raw = rep.colorAt(x: x, y: y), raw.alphaComponent > 0.1 else { continue }
            n.opaque += 1
            // The mascot's coral (#D97757), in the bitmap's own colour space or converted to sRGB.
            func near(_ col: NSColor) -> Bool {
                let r = col.redComponent * 255, g = col.greenComponent * 255, b = col.blueComponent * 255
                return abs(r - 217) < 14 && abs(g - 119) < 14 && abs(b - 87) < 14
            }
            let isClay = near(raw) || (raw.usingColorSpace(.sRGB).map(near) ?? false)
            if isClay { n.clay += 1 }
        }
    }
    return n
}

for mood in [Mood.idle, .working, .waiting, .done] {
    for t in [0.0, 0.5, 2.0, 4.0] {
        let scene = Scene(mood: mood, t: t, title: "", subtitle: "")
        for (w, h, name) in [(128, 80, "desktop"), (34, 22, "menu bar")] {
            // Draw into a box with a margin around it, to see nothing spills outside.
            let box = CGRect(x: 10, y: 10, width: w, height: h)
            let rep = render(width: w + 20, height: h + 20) { c in Renderer.draw(c, bounds: box, scene: scene, compact: true) }
            let inside = count(rep, in: box), spill = count(rep, outside: box.insetBy(dx: -1, dy: -1))
            let area = w * h
            check(inside.opaque > area / 20, "\(mood) t=\(t) \(name): mascot drawn (\(inside.opaque) px)")
            check(inside.clay > area / 50, "\(mood) t=\(t) \(name): coral body visible (\(inside.clay) px)")
            check(spill.opaque == 0, "\(mood) t=\(t) \(name): nothing drawn outside its box (\(spill.opaque) px)")
        }
    }
}

// The menu bar image and the still icon have the right size and draw something.
let menuImg = MenuBarMascot.image(Scene(mood: .working, t: 1, title: "", subtitle: ""))
check(menuImg.size == NSSize(width: 34, height: 22) && !menuImg.isTemplate, "menu bar image is 34×22 and in colour")
if let tiff = menuImg.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
    check(count(rep).clay > 10, "menu bar image shows the mascot")
} else { check(false, "menu bar image renders") }

// MARK: Settings

Settings.modelOverride = "Mac14,2"   // MacBook Air M2: no Touch Bar
check(!Settings.hasTouchBar, "Mac14,2 has no Touch Bar")
check(Settings.desktopMode && Settings.menuBarMascot && !Settings.touchBarMode, "no Touch Bar: desktop + menu bar on, Touch Bar off")
Settings.touchBarMode = true
check(!Settings.touchBarMode, "Touch Bar mode can't be turned on without a Touch Bar")
Settings.modelOverride = "MacBookPro16,1"
check(Settings.hasTouchBar && Settings.touchBarMode && !Settings.desktopMode && !Settings.menuBarMascot,
      "Touch Bar Mac: Touch Bar on, desktop + animated menu bar off")
check(Settings.isTouchBarModel("Mac14,7") && Settings.isTouchBarModel("MacBookPro13,2") && !Settings.isTouchBarModel("Mac15,12"),
      "Touch Bar model list")
Settings.modelOverride = "Mac14,2"
Settings.store.set(true, forKey: "forceTouchBar")
check(Settings.hasTouchBar, "forceTouchBar override")
Settings.store.removeObject(forKey: "forceTouchBar")

check(Settings.onlyWithClaude && !Settings.runCommands && Settings.overFullScreen && Settings.desktopSize == .medium,
      "defaults: only with Claude, type without Return, over full-screen, medium")
Settings.store.set(false, forKey: "onlyWithClaude")
Settings.store.set(true, forKey: "runCommands")
check(!Settings.onlyWithClaude && Settings.runCommands, "older keys (onlyWithClaude, runCommands) keep their names")

var notified = 0
let obs = NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: nil) { _ in notified += 1 }
Settings.desktopSize = .large
check(notified == 1 && Settings.desktopSize == .large, "changing a setting posts one notification")
NotificationCenter.default.removeObserver(obs)

Settings.setDesktopOrigin(CGPoint(x: 120, y: 340), display: "7")
Settings.store.set("7", forKey: "desktopDisplay")
check(Settings.desktopOrigin(display: "7") == CGPoint(x: 120, y: 340), "desktop position saved per display")
Settings.resetDesktopOrigins()
check(Settings.desktopOrigin(display: "7") == nil && Settings.store.string(forKey: "desktopDisplay") == nil,
      "reset position forgets the spot and the display")

// MARK: Placement

let screen = CGRect(x: 0, y: 0, width: 1440, height: 870)
let size = CGSize(width: 230, height: 128)
check(Placement.desktopOrigin(saved: nil, size: size, screens: [screen], main: screen) == CGPoint(x: 1440 - 230 - 16, y: 12),
      "default: bottom-right above the Dock")
check(Placement.desktopOrigin(saved: CGPoint(x: 300, y: 400), size: size, screens: [screen], main: screen) == CGPoint(x: 300, y: 400),
      "a saved spot on screen is kept")
check(Placement.desktopOrigin(saved: CGPoint(x: 3000, y: 400), size: size, screens: [screen], main: screen) == CGPoint(x: 1194, y: 12),
      "a saved spot off every screen goes back to the corner")

let pop = CGSize(width: 400, height: 200)
let atRight = Placement.popout(anchor: CGRect(x: 1300, y: 20, width: 100, height: 70), size: pop, screen: screen)
check(atRight.maxX <= 1300 && screen.contains(atRight), "mascot at the right edge: panel opens to its left")
let atLeft = Placement.popout(anchor: CGRect(x: 10, y: 400, width: 100, height: 70), size: pop, screen: screen)
check(atLeft.minX >= 110 && screen.contains(atLeft), "mascot at the left edge: panel opens to its right")
let menuBar = Placement.popout(anchor: CGRect(x: 1200, y: 870, width: 34, height: 24), size: pop, screen: screen, preferBelow: true)
check(menuBar.maxY <= 870 && screen.contains(menuBar), "from the menu bar: panel opens below, on screen")

// MARK: Desktop window

let panel = DesktopMascotPanel()
check(panel.styleMask.contains(.nonactivatingPanel) && panel.styleMask.contains(.borderless) && !panel.canBecomeKey,
      "desktop panel never takes focus")
check(!panel.isOpaque && panel.backgroundColor == .clear && !panel.hasShadow, "desktop panel is clear")
panel.applyFloating(overFullScreen: true)
check(panel.level == .statusBar && panel.collectionBehavior.contains(.fullScreenAuxiliary) && panel.collectionBehavior.contains(.canJoinAllSpaces),
      "over full-screen apps: status bar level + full-screen auxiliary, on every Space")
panel.applyFloating(overFullScreen: false)
check(panel.level == .floating && !panel.collectionBehavior.contains(.fullScreenAuxiliary) && panel.collectionBehavior.contains(.canJoinAllSpaces),
      "not over full-screen apps: floating level, on every Space")

for s in Settings.Size.allCases {
    for label in [true, false] {
        let g = DesktopLayout(size: s, label: label)
        let win = CGRect(origin: .zero, size: g.window)
        check(win.contains(g.mascot) && win.contains(g.body) && g.mascot.contains(g.body.insetBy(dx: 5, dy: 0)),
              "\(s) label=\(label): mascot and its hit area fit the window")
        if let l = g.label { check(win.contains(l) && l.minY >= g.mascot.maxY, "\(s): status text sits under the mascot") }
    }
}
check(DesktopLayout(size: .medium, label: false).window.height < 110, "medium without text is about 120 × 90")

// The whole desktop view (mascot + status pill) renders.
let view = DesktopMascotView(model: StatusModel())
view.geometry = DesktopLayout(size: .medium, label: true)
view.frame = CGRect(origin: .zero, size: view.geometry.window)
view.frameTick()
if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
    view.cacheDisplay(in: view.bounds, to: rep)
    let px = count(rep)
    check(px.clay > 300 && px.opaque > px.clay, "desktop view draws the mascot and the status pill (opaque \(px.opaque), coral \(px.clay), rep \(rep.pixelsWide)x\(rep.pixelsHigh) \(rep.colorSpaceName.rawValue))")
} else { check(false, "desktop view renders") }

// MARK: Commands and chips

let cmds = [SlashCommand(name: "clear", kind: .builtin), SlashCommand(name: "compact", kind: .builtin),
            SlashCommand(name: "postman:compare", kind: .plugin)]
check(CommandFilter.filter(cmds, "comp").map(\.name) == ["compact", "postman:compare"], "filter 'comp': prefix match first, /clear dropped")
check(CommandFilter.filter(cmds, "/CL").map(\.name) == ["clear"], "filter ignores case and a typed /")
check(CommandFilter.filter(cmds, "  ").count == 3, "empty filter keeps everything")

check(ChipLists.details(nil, nil).isEmpty, "no session: no detail chips")
var d = SessionDetails()
d.model = "claude-opus-5-5"; d.contextTokens = 50_000; d.project = "touchbar-claude"; d.branch = "main"
var l = Limits(); l.contextLimit = 200_000; l.fiveHour = 40; l.fiveReset = Date().timeIntervalSince1970 + 3600
let chips = ChipLists.details(d, l)
check(chips.map(\.label.first) == ["M", "C", "5", "P"], "detail chips: model, context, 5 hours, project")
check(chips[1].gauge == 0.25 && chips[3].value == "touchbar-claude (main)", "context gauge and project/branch")
let stats = ChipLists.stats(account: nil, usage: nil, details: nil, limits: nil, today: TodayStats.Totals(tokens: 1_500_000, output: 0, prompts: 4, sessions: 2))
check(stats.map(\.label) == ["ACCOUNT", "PLAN USAGE", "TOKENS TODAY", "PROMPTS", "SESSIONS"] && stats[3].value == "4",
      "stats chips without usage")

UserDefaults().removePersistentDomain(forName: suite)
check(StatsRenderer.ago(2 * 3600 + 60) == "2h ago" && StatsRenderer.ago(7 * 60) == "7m ago", "usage age reads 7m / 2h ago")
print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
