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

// MARK: Claude Code's words

let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("claudebuddy-checks-\(getpid())")
try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)

/// A made-up "program": junk bytes with the two arrays somewhere inside (no copy of Claude Code's list).
func fakeProgram(_ name: String, junk: Int, working: String, done: String) -> URL {
    var d = Data((0..<junk).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
    d.append(Data(working.utf8))
    d.append(Data((0..<junk).map { UInt8(truncatingIfNeeded: $0 &* 17) }))
    d.append(Data(done.utf8))
    d.append(Data(repeating: 0, count: 100))
    let url = scratch.appendingPathComponent(name)
    try? d.write(to: url)
    return url
}
let sampleWords = ["Accomplishing", "Actioning"] + (1...30).map { "Testword\(String(repeating: "x", count: $0 % 9))ing" } + ["Beboppin'"]
let workingJS = "[" + sampleWords.map { "\"\($0.replacingOccurrences(of: "'", with: "\\'"))\"" }.joined(separator: ",") + "]"
let doneJS = #"["Baked","Brewed","Saut\xE9ed","Cr\u00e8med","Worked"]"#
// Small pieces (4 KB) so both arrays straddle a piece boundary somewhere.
let fake = fakeProgram("fake-claude", junk: 4000, working: workingJS, done: doneJS)
let lists = ClaudeWords.extract(from: fake, chunk: 4096)
check(lists?.working == sampleWords, "word list read from the program (with \\' escapes), across piece boundaries")
check(lists?.done == ["Baked", "Brewed", "Sautéed", "Crèmed", "Worked"], "done words read, \\xE9 and \\u00e8 decoded")
for start in [0, 100, 3000, 4095, 4096, 4097] {
    let u = fakeProgram("fake-\(start)", junk: start, working: workingJS, done: doneJS)
    check(ClaudeWords.extract(from: u, chunk: 4096)?.working.count == sampleWords.count, "array starting at byte \(start) is found")
}
let truncated = fakeProgram("fake-truncated", junk: 10, working: String(workingJS.dropLast(40)), done: doneJS)
check(ClaudeWords.extract(from: truncated) == nil, "an unfinished array is rejected")
check(ClaudeWords.parseArray(Data(#"["a","b"]"#.utf8)) == ["a", "b"] && ClaudeWords.parseArray(Data(#"["a",b]"#.utf8)) == nil,
      "array parsing: strict about quotes")
check(!ClaudeWords.valid(["Accomplishing", "Actioning"], atLeast: 20), "a 2-word list is rejected")
check(!ClaudeWords.valid(sampleWords + [String(repeating: "a", count: 300)], atLeast: 20), "a 300-letter entry is rejected")
check(!ClaudeWords.valid(sampleWords + ["rm -rf /;"], atLeast: 20), "an entry with code-like characters is rejected")
check(ClaudeWords.extract(from: scratch.appendingPathComponent("missing")) == nil, "no program: nothing read")
check(ClaudeWords.working.count >= SpinnerVerbs.all.count, "before anything is read, the mascot's own words are used")

// spinnerVerbs: Claude Code's rule
let base = ["Baking", "Brewing"]
func custom(_ json: String) -> ClaudeWords.Custom? { ClaudeWords.parseCustom(Data(json.utf8)) }
check(ClaudeWords.apply(custom(#"{"spinnerVerbs":{"mode":"append","verbs":["Vibing"]}}"#), to: base) == ["Baking", "Brewing", "Vibing"], "spinnerVerbs append")
check(ClaudeWords.apply(custom(#"{"spinnerVerbs":{"mode":"replace","verbs":["Vibing"]}}"#), to: base) == ["Vibing"], "spinnerVerbs replace")
check(ClaudeWords.apply(custom(#"{"spinnerVerbs":{"mode":"replace","verbs":[]}}"#), to: base) == base, "spinnerVerbs replace with none keeps the defaults")
check(ClaudeWords.apply(custom(#"{"theme":"dark"}"#), to: base) == base, "no spinnerVerbs: defaults")
check(ClaudeWords.apply(custom(#"{"spinnerVerbs":{"mode":"shuffle","verbs":["X"]}}"#), to: base) == base && custom("not json") == nil,
      "a malformed spinnerVerbs is ignored")

check(ClaudeWords.versionLess("2.1.99", "2.1.332") && ClaudeWords.versionLess("2.1.332", "2.10.0") && !ClaudeWords.versionLess("2.1.332", "2.1.332"),
      "versions compare as numbers")
check(ClaudeWords.version(in: "/x/claude/versions/2.1.332") == "2.1.332" && ClaudeWords.version(in: "/usr/local/bin/claude") == nil, "version from a path")

// "Cooked for 1m 32s": indexes worked out separately with Claude Code's JavaScript formula
for (uuid, n, want) in [("8f1c2a3b-0d4e-4f5a-9b6c-7d8e9fa0b1c2", 8, 5), ("8f1c2a3b-0d4e-4f5a-9b6c-7d8e9fa0b1c2", 7, 4),
                        ("8f1c2a3b-0d4e-4f5a-9b6c-7d8e9fa0b1c2", 187, 40), ("3e7d1f42-9a0b-4c6d-8e2f-1a3b5c7d9e0f", 7, 6),
                        ("3e7d1f42-9a0b-4c6d-8e2f-1a3b5c7d9e0f", 187, 108), ("c0ffee00-1234-4abc-8def-0123456789ab", 7, 2),
                        ("c0ffee00-1234-4abc-8def-0123456789ab", 187, 90), ("a", 187, 97), ("", 8, 0)] {
    check(ClaudeWords.doneIndex(uuid, count: n) == want, "done word for \(uuid.prefix(8)) of \(n): \(want)")
}
for (ms, want) in [(0, "0s"), (12_400, "12s"), (59_999, "59s"), (60_000, "1m 0s"), (92_000, "1m 32s"), (119_600, "2m 0s"),
                   (3_599_600, "1h 0m 0s"), (3_840_000, "1h 4m 0s"), (90_061_000, "1d 1h 1m")] {
    check(ClaudeWords.duration(ms: ms) == want, "duration \(ms) ms reads \(want) (got \(ClaudeWords.duration(ms: ms)))")
}

// One word per turn
let words = StatusModel()
var s1 = StatusModel.Session(id: "s1", state: "working", since: 100, workStart: 100, updated: 100, tool: "")
let first = words.turnWord(s1)
check((0..<100).allSatisfy { _ in words.turnWord(s1) == first }, "the same word for the whole turn")
let s2 = StatusModel.Session(id: "s2", state: "working", since: 100, workStart: 100, updated: 100, tool: "")
_ = words.turnWord(s2)
check(words.turnWord(s1) == first, "another session doesn't change this one's word")
var changed = false
for n in 0..<40 { s1.workStart = 200 + Double(n); if words.turnWord(s1) != first { changed = true; break } }
check(changed, "a new turn picks a new word")

// The to-do in progress
ClaudeWords.home = scratch
let tasks = scratch.appendingPathComponent(".claude/tasks/sess-1")
try? FileManager.default.createDirectory(at: tasks, withIntermediateDirectories: true)
func task(_ n: Int, _ json: String) { try? Data(json.utf8).write(to: tasks.appendingPathComponent("\(n).json")) }
task(1, #"{"id":"1","subject":"Plan","activeForm":"Planning","status":"completed"}"#)
task(2, #"{"id":"2","subject":"Run the tests","activeForm":"Running  the\ntests","status":"in_progress"}"#)
task(10, #"{"id":"10","subject":"Later","activeForm":"Doing later","status":"in_progress"}"#)
check(ClaudeWords.activeTask(session: "sess-1") == (true, "Running the tests"), "in-progress task: its activeForm, spaces tidied, first by number")
task(2, #"{"id":"2","subject":"Run the tests","status":"in_progress"}"#)
check(ClaudeWords.activeTask(session: "sess-1").text == "Run the tests", "no activeForm: the subject")
task(2, #"{"id":"2","subject":"Run the tests","status":"pending"}"#)
task(10, #"{"id":"10","subject":"Later","status":"completed"}"#)
check(ClaudeWords.activeTask(session: "sess-1") == (true, nil), "nothing in progress: the turn's word")
check(ClaudeWords.activeTask(session: "no-such").known == false, "no task folder: look in the transcript instead")
check(ClaudeWords.inProgress([["content": "Fix bug", "activeForm": "Fixing the bug", "status": "in_progress"]], subjectKey: "content") == "Fixing the bug",
      "TodoWrite list: same rule")

// The transcript: the last turn_duration and TodoWrite, sidechain lines skipped
let tx = scratch.appendingPathComponent("t.jsonl")
let lines = [
    #"{"type":"assistant","timestamp":"2026-12-01T10:00:00.000Z","message":{"model":"claude-opus-5-5","usage":{"input_tokens":10},"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"content":"Old","activeForm":"Olding","status":"in_progress"}]}}]}}"#,
    #"{"type":"assistant","timestamp":"2026-12-01T10:00:01.000Z","message":{"model":"claude-opus-5-5","usage":{"input_tokens":10},"content":[{"type":"tool_use","name":"TodoWrite","input":{"todos":[{"content":"Write tests","activeForm":"Writing tests","status":"in_progress"}]}}]}}"#,
    #"{"type":"system","subtype":"turn_duration","durationMs":5000,"uuid":"old-turn","timestamp":"2026-12-01T10:00:02.000Z"}"#,
    #"{"type":"system","subtype":"turn_duration","durationMs":92000,"uuid":"8f1c2a3b-0d4e-4f5a-9b6c-7d8e9fa0b1c2","timestamp":"2026-12-01T10:05:00.000Z"}"#,
    #"{"type":"system","subtype":"turn_duration","isSidechain":true,"durationMs":1,"uuid":"subagent","timestamp":"2026-12-01T10:06:00.000Z"}"#,
]
try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: tx)
let txd = TranscriptReader().details(transcript: tx.path)
check(txd?.lastTurn?.uuid == "8f1c2a3b-0d4e-4f5a-9b6c-7d8e9fa0b1c2" && txd?.lastTurn?.durationMs == 92000 && txd?.lastTurn?.at != nil,
      "transcript: the last turn_duration of the main session")
check(txd?.todos?.map(\.activeForm) == ["Writing tests"], "transcript: the latest TodoWrite list")

// A long transcript: the first read starts near the end (here 600 bytes, inside an old line), skips the cut-off
// line, and still finds the latest values; later lines are read as they come.
do {
    let long = scratch.appendingPathComponent("long.jsonl")
    let old = #"{"type":"assistant","timestamp":"2026-12-01T09:00:00.000Z","message":{"model":"claude-haiku-5-5","usage":{"input_tokens":1}}}"#
    let latest = #"{"type":"assistant","timestamp":"2026-12-01T10:00:00.000Z","message":{"model":"claude-opus-5-5","usage":{"input_tokens":42000}}}"#
    try? Data((Array(repeating: old, count: 40) + [lines[3], latest]).joined(separator: "\n").appending("\n").utf8).write(to: long)
    let saved = TranscriptReader.firstReadLimit
    TranscriptReader.firstReadLimit = 600
    let r = TranscriptReader()
    let first = r.details(transcript: long.path)
    check(first?.model == "claude-opus-5-5" && first?.contextTokens == 42000 && first?.lastTurn?.durationMs == 92000,
          "long transcript: the first read takes the end only, and finds the latest reply and turn")
    let fh = try? FileHandle(forWritingTo: long)
    _ = try? fh?.seekToEnd()
    fh?.write(Data((#"{"type":"assistant","timestamp":"2026-12-01T10:01:00.000Z","message":{"model":"claude-sonnet-5-5","usage":{"input_tokens":43000}}}"# + "\n").utf8))
    try? fh?.close()
    check(r.details(transcript: long.path)?.model == "claude-sonnet-5-5", "long transcript: lines added later are read")
    TranscriptReader.firstReadLimit = saved
}
ClaudeWords.home = FileManager.default.homeDirectoryForCurrentUser
try? FileManager.default.removeItem(at: scratch)

// The real Claude Code on this Mac, when there is one
if let real = ClaudeWords.candidates().first {
    let t0 = Date()
    let l = ClaudeWords.extract(from: real)
    let secs = Date().timeIntervalSince(t0)
    check((l?.working.count ?? 0) >= 100 && l?.working.contains("Actioning") == true && l?.done.count == 8,
          "installed Claude Code (\(real.lastPathComponent)): \(l?.working.count ?? 0) words, \(l?.done.count ?? 0) done words, read in \(String(format: "%.1f", secs)) s")
} else {
    print("skip  no Claude Code installed: the live word list wasn't checked")
}

check(StatsRenderer.ago(2 * 3600 + 60) == "2h ago" && StatsRenderer.ago(7 * 60) == "7m ago", "usage age reads 7m / 2h ago")

// MARK: CPU: frames that look the same are not drawn again

func idleScene(_ t: Double) -> Scene { Scene(mood: .idle, t: t, title: "Ready", subtitle: "") }
let menuPPU = MenuBarMascot.size.height * 2 / Renderer.unitsHigh
check(Renderer.frameKey(idleScene(3.2), compact: true, pixelsPerUnit: menuPPU) == Renderer.frameKey(idleScene(3.2), compact: true, pixelsPerUnit: menuPPU),
      "the same scene gives the same frame key")
check(Renderer.frameKey(Scene(mood: .working, t: 1, title: "", subtitle: ""), compact: true, pixelsPerUnit: menuPPU)
      != Renderer.frameKey(Scene(mood: .working, t: 1.05, title: "", subtitle: ""), compact: true, pixelsPerUnit: menuPPU),
      "busy moods get a new key every frame")
check(Renderer.frameKey(idleScene(1), compact: true, pixelsPerUnit: menuPPU) != Renderer.frameKey(Scene(mood: .waiting, t: 1, title: "", subtitle: ""), compact: true, pixelsPerUnit: menuPPU),
      "a mood change gives a new key")
do {
    let f = MascotFrames()
    let a = f.image(idleScene(0.5), scale: 2, size: MenuBarMascot.size, space: MenuBarMascot.sRGB)
    let b = f.image(idleScene(0.5), scale: 2, size: MenuBarMascot.size, space: MenuBarMascot.sRGB)
    check(a != nil && a === b && f.drawn == 1, "the same frame twice is drawn once and gives the same image")
    // 10 s of idle at 8 fps: far fewer drawings than frames, but the animation still moves.
    let menu = MascotFrames(), desk = MascotFrames()
    var keys = Set<Renderer.FrameKey>()
    for i in 0..<80 {
        let s = idleScene(20 + Double(i) / 8)
        _ = menu.image(s, scale: 2, size: MenuBarMascot.size, space: MenuBarMascot.sRGB)
        _ = desk.image(s, scale: 2, size: NSSize(width: 107, height: 68), space: MenuBarMascot.sRGB)
        keys.insert(Renderer.frameKey(s, compact: true, pixelsPerUnit: menuPPU))
    }
    check(menu.drawn > 1 && menu.drawn < 60, "menu bar, 80 idle frames: \(menu.drawn) drawn")
    // The key is only safe if frames that share it really look alike: none of their pixels may differ by more
    // than the soft edge a quarter-pixel shift gives.
    func pixels(_ s: Scene) -> [UInt8] {
        let img = MenuBarMascot.cgImage(s, scale: 2)!
        var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
        CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                  space: MenuBarMascot.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            .draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        return px
    }
    var firstOfKey: [Renderer.FrameKey: [UInt8]] = [:], worst = 0
    for i in 0..<80 {
        let s = idleScene(20 + Double(i) / 8), key = Renderer.frameKey(s, compact: true, pixelsPerUnit: menuPPU)
        let px = pixels(s)
        if let first = firstOfKey[key] { worst = max(worst, zip(first, px).map { abs(Int($0) - Int($1)) }.max() ?? 0) }
        else { firstOfKey[key] = px }
    }
    check(worst <= 128, "frames with the same key look alike (largest pixel difference \(worst) of 255)")
    check(desk.drawn >= menu.drawn, "desktop size changes at least as often as menu bar size (\(desk.drawn) vs \(menu.drawn))")
}

// The window server's own layout (BGRA) in the screen's colour space looks the same as the old sRGB RGBA.
/// The image as it looks: drawn (colour-matched by Core Graphics, as the screen does) into a plain sRGB RGBA
/// bitmap, then the average of its opaque pixels.
func averageColour(_ img: CGImage) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: MenuBarMascot.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, n: CGFloat = 0
    for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] == 255 {
        r += CGFloat(px[i]); g += CGFloat(px[i + 1]); b += CGFloat(px[i + 2]); n += 1
    }
    return n == 0 ? (0, 0, 0) : (r / n / 255, g / n / 255, b / n / 255)
}
if let p3 = CGColorSpace(name: CGColorSpace.displayP3),
   let newImg = MenuBarMascot.cgImage(idleScene(0.5), scale: 2, space: p3) {
    let ctx = CGContext(data: nil, width: newImg.width, height: newImg.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: MenuBarMascot.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: CGFloat(newImg.height)); ctx.scaleBy(x: 2, y: -2)
    Renderer.draw(ctx, bounds: CGRect(origin: .zero, size: MenuBarMascot.size), scene: idleScene(0.5), compact: true)
    let old = averageColour(ctx.makeImage()!), new = averageColour(newImg)
    check(newImg.bitmapInfo.rawValue & CGBitmapInfo.byteOrderMask.rawValue == CGBitmapInfo.byteOrder32Little.rawValue,
          "mascot bitmaps use the window server's BGRA order")
    check(abs(old.r - new.r) < 0.02 && abs(old.g - new.g) < 0.02 && abs(old.b - new.b) < 0.02,
          "the colours are the same in Display P3 as in sRGB (\(old) vs \(new))")
}

// Frame rate
let fi = AppDelegate.frameInterval
check(fi(true, false, false, true) == 1.0 / 30, "Touch Bar: 30 fps")
check(fi(false, true, true, false) == 1.0 / 20, "busy: 20 fps")
check(fi(false, true, false, false) == 1.0 / 8, "idle: 8 fps")
check(fi(false, true, true, true) == 1.0 / 8, "busy on battery: 8 fps")
check(fi(false, false, true, false) == 0.5, "nothing to see (asleep, locked, covered, or no mascot): twice a second")

print("\(passes) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
