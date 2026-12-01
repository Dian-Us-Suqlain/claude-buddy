import Cocoa
import QuartzCore

// MARK: - Private Touch Bar API (the same calls Pock / MTMR use to own the Touch Bar globally)

enum PrivateTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ on: Bool) {
        guard let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        typealias F = @convention(c) (CFString, Bool) -> Void
        unsafeBitCast(sym, to: F.self)(id.rawValue as CFString, on)
    }

    static func showCloseBox(_ on: Bool) {
        guard let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        typealias F = @convention(c) (Bool) -> Void
        unsafeBitCast(sym, to: F.self)(on)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = NSSelectorFromString("addSystemTrayItem:")
        guard let m = class_getClassMethod(NSTouchBarItem.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBarItem.self, sel, item)
    }

    static func present(_ bar: NSTouchBar, trayId: NSTouchBarItem.Identifier) {
        let sel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        guard let m = class_getClassMethod(NSTouchBar.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBar, NSString) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar, trayId.rawValue as NSString)
    }

    static func minimize(_ bar: NSTouchBar) {
        let sel = NSSelectorFromString("minimizeSystemModalTouchBar:")
        guard let m = class_getClassMethod(NSTouchBar.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar)
    }
}

// MARK: - Status model (reads the files the Claude Code hook writes)

final class StatusModel {
    struct Session { var id: String; var state: String; var since: Double; var workStart: Double; var updated: Double; var tool: String }

    /// `-sessionsDir <path>` (a launch argument, used only by tests/cpu.sh) reads a made-up session folder instead.
    static let dir = UserDefaults.standard.string(forKey: "sessionsDir").map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/claudebar/sessions")
    static let doneHold: Double = 60         // wave the flag this long, then go back to idle
    static let staleWorking: Double = 20 * 60

    private(set) var mood: Mood = .idle
    private(set) var animStart = CACurrentMediaTime()
    private(set) var sessions: [Session] = []
    private var lastPoll = 0.0
    private var preview: (mood: Mood, until: Double, word: String, done: String?)?
    var onMoodChange: ((Mood) -> Void)?
    /// Each session's word for its current turn: Claude Code picks one per turn and keeps it.
    private var turnWords: [String: (workStart: Double, word: String)] = [:]
    private var taskCache: (sid: String, at: Double, value: (known: Bool, text: String?))?

    func tick() {
        let now = CACurrentMediaTime()
        guard now - lastPoll >= 0.4 else { return }
        lastPoll = now
        sessions = Self.readSessions()
        let ids = Set(sessions.map(\.id))
        turnWords = turnWords.filter { ids.contains($0.key) }
        var m = computeMood()
        if let p = preview {
            if now < p.until { m = p.mood } else { preview = nil }
        }
        setMood(m)
    }

    func startPreview(_ m: Mood) {
        preview = (m, CACurrentMediaTime() + (m == .done ? 20 : 12), ClaudeWords.working.randomElement() ?? "Working",
                   ClaudeWords.done.randomElement())
        mood = m == .idle ? .working : .idle   // force a change so the animation restarts
        lastPoll = 0
        tick()
    }

    private func setMood(_ m: Mood) {
        guard m != mood else { return }
        mood = m
        animStart = CACurrentMediaTime()
        onMoodChange?(m)
    }

    private static func readSessions() -> [Session] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: dir.path) else { return [] }
        let now = Date().timeIntervalSince1970
        var out: [Session] = []
        for f in files where !f.hasPrefix(".") {
            let url = dir.appendingPathComponent(f)
            guard let s = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let parts = s.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 4).map(String.init)
            guard parts.count >= 4, let since = Double(parts[1]), let ws = Double(parts[2]), let up = Double(parts[3]) else { continue }
            if now - up > 12 * 3600 { try? fm.removeItem(at: url); continue }   // abandoned session
            out.append(Session(id: f, state: parts[0], since: since, workStart: ws, updated: up, tool: parts.count > 4 ? parts[4] : ""))
        }
        return out
    }

    var working: [Session] {
        let now = Date().timeIntervalSince1970
        return sessions.filter { $0.state == "working" && now - $0.updated < Self.staleWorking }
    }
    var waiting: [Session] { sessions.filter { $0.state == "waiting" } }
    var done: [Session] {
        let now = Date().timeIntervalSince1970
        return sessions.filter { $0.state == "done" && now - $0.since < Self.doneHold }
    }

    private func computeMood() -> Mood {
        if !waiting.isEmpty { return .waiting }
        if !working.isEmpty { return .working }
        if !done.isEmpty { return .done }
        return .idle
    }

    // MARK: Details (shown when you tap the mascot)

    private let reader = TranscriptReader()
    private var detailCache: (at: Double, sid: String?, details: SessionDetails?, limits: Limits?)?

    /// The session the bar is currently about: the one driving the mood, else the most recent.
    var focusSession: Session? {
        let group: [Session]
        switch mood {
        case .waiting: group = waiting
        case .working: group = working
        case .done: group = done
        case .idle: group = sessions
        }
        return (group.isEmpty ? sessions : group).max { $0.updated < $1.updated }
    }

    func detailInfo() -> (SessionDetails?, Limits?) {
        let now = CACurrentMediaTime()
        let sid = focusSession?.id
        if let c = detailCache, now - c.at < 1, c.sid == sid { return (c.details, c.limits) }
        var d: SessionDetails?
        if let sid {
            let meta = Self.dir.deletingLastPathComponent().appendingPathComponent("meta/\(sid)")
            if let lines = (try? String(contentsOf: meta, encoding: .utf8))?.components(separatedBy: "\n"), lines.count > 1 {
                var info = reader.details(transcript: lines[0]) ?? SessionDetails()
                // Lines 5-6 come from the hook; a session last seen by an older hook only has its folder.
                info.project = lines.count > 5 ? lines[4] : (lines[1] as NSString).lastPathComponent
                info.branch = lines.count > 5 ? lines[5] : ""
                d = info
            }
        }
        var l: Limits?
        if let sid, let d { l = Limits.read(sessionId: sid, details: d) }
        detailCache = (now, sid, d, l)
        return (d, l)
    }

    // MARK: Jump to the session (tap)

    /// Brings the app running the focus session to the front (Terminal, iTerm, VS Code, Claude...).
    func activateFocusApp() {
        focusApp()?.bringToFront()
    }

    /// The hook's notes on a session: transcript, cwd, app, ancestor pids, project, branch, project commands.
    func meta(_ sid: String) -> [String] {
        let url = Self.dir.deletingLastPathComponent().appendingPathComponent("meta/\(sid)")
        return (try? String(contentsOf: url, encoding: .utf8))?.components(separatedBy: "\n") ?? []
    }

    /// The GUI app hosting a session: walk up from its first ancestor still alive, else its bundle id.
    private static func hostApp(_ lines: [String]) -> NSRunningApplication? {
        let pids = (lines.count > 3 ? lines[3] : "").split(separator: " ").compactMap { pid_t($0) }
        if let live = pids.first(where: { kill($0, 0) == 0 }), let app = guiApp(above: live) { return app }
        if lines.count > 2, !lines[2].isEmpty {
            return NSRunningApplication.runningApplications(withBundleIdentifier: lines[2]).first
        }
        return nil
    }

    func focusApp() -> NSRunningApplication? {
        if let sid = focusSession?.id, let app = Self.hostApp(meta(sid)) { return app }
        // No session info: fall back to the Claude desktop app if it's open.
        return NSRunningApplication.runningApplications(withBundleIdentifier: CommandCatalog.desktopBundleId).first
    }

    /// Where a slash command should go: the app you're in, if it runs a Claude session (its most
    /// recent one), else the app of the session the bar is about.
    func commandTarget() -> (app: NSRunningApplication?, meta: [String]) {
        if let front = NSWorkspace.shared.frontmostApplication {
            for s in sessions.sorted(by: { $0.updated > $1.updated }) {
                let lines = meta(s.id)
                if Self.hostApp(lines)?.processIdentifier == front.processIdentifier { return (front, lines) }
            }
        }
        return (focusApp(), focusSession.map { meta($0.id) } ?? [])
    }

    private var usageCache: (at: Double, usage: AccountUsage?)?
    /// Plan usage from the newest status line snapshot of any session (account-wide).
    func accountUsage() -> AccountUsage? {
        let now = CACurrentMediaTime()
        if let c = usageCache, now - c.at < 2 { return c.usage }
        let u = AccountUsage.latest()
        usageCache = (now, u)
        return u
    }

    private static func guiApp(above pid: pid_t) -> NSRunningApplication? {
        var p = pid
        for _ in 0..<20 where p > 1 {
            if let app = NSRunningApplication(processIdentifier: p), app.activationPolicy == .regular { return app }
            p = parentPid(p)
        }
        return nil
    }

    private static func parentPid(_ pid: pid_t) -> pid_t {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return 0 }
        return info.kp_eproc.e_ppid
    }

    // MARK: Text for the bar

    func scene() -> Scene {
        let t = CACurrentMediaTime() - animStart
        let now = Date().timeIntervalSince1970
        let isPreview = preview != nil
        switch mood {
        case .idle:
            return Scene(mood: .idle, t: t, title: "Ready", subtitle: "Waiting for your prompt")
        case .waiting:
            let n = waiting.count
            return Scene(mood: .waiting, t: t, title: "Needs you",
                         subtitle: n > 1 ? "\(n) sessions are asking for permission" : "Claude is asking for permission")
        case .working:
            let w = working.sorted { $0.updated > $1.updated }
            var sub: String
            if let s = w.first, !isPreview {
                sub = "\(Self.label(for: s.tool)) · \(Self.duration(now - s.workStart))"
                if w.count > 1 { sub += " · \(w.count) sessions" }
            } else {
                sub = "Editing files · \(Self.duration(t))"
            }
            let words: String
            if let p = preview {
                words = p.word
            } else if let s = w.first {
                words = activeTodo(s) ?? turnWord(s)
            } else {
                words = "Working"
            }
            return Scene(mood: .working, t: t, title: words.hasSuffix("…") ? words : words + "…", subtitle: sub)
        case .done:
            var sub = "All finished"
            if let p = preview {
                if let word = p.done { sub = "\(word) for 12s" }
            } else if let s = done.max(by: { $0.since < $1.since }) {
                if let line = claudeDoneLine(s) {
                    sub = line
                } else if s.workStart > 0, s.since > s.workStart {
                    sub = "Finished in \(Self.duration(s.since - s.workStart))"   // until Claude Code has written its own line
                }
            }
            return Scene(mood: .done, t: t, title: "Done!", subtitle: sub)
        }
    }

    /// The session's word for this turn: a new one when a new prompt starts a turn.
    func turnWord(_ s: Session) -> String {
        if let tw = turnWords[s.id], tw.workStart == s.workStart { return tw.word }
        let word = ClaudeWords.working.randomElement() ?? "Working"
        turnWords[s.id] = (s.workStart, word)
        return word
    }

    /// The to-do Claude Code is showing instead of its word, if one is in progress (looked up once a second).
    private func activeTodo(_ s: Session) -> String? {
        let now = CACurrentMediaTime()
        var task: (known: Bool, text: String?)
        if let c = taskCache, c.sid == s.id, now - c.at < 1 {
            task = c.value
        } else {
            task = ClaudeWords.activeTask(session: s.id)
            taskCache = (s.id, now, task)
        }
        if task.known { return task.text }
        // Older Claude Code: the last TodoWrite in the transcript (only known for the session the mascot is about).
        guard focusSession?.id == s.id, let todos = detailInfo().0?.todos else { return nil }
        return ClaudeWords.inProgress(todos.map { ["content": $0.content, "activeForm": $0.activeForm, "status": $0.status] },
                                      subjectKey: "content")
    }

    /// "Cooked for 1m 32s": Claude Code's line for this session's last turn, once it has written it.
    private func claudeDoneLine(_ s: Session) -> String? {
        guard focusSession?.id == s.id, let turn = detailInfo().0?.lastTurn,
              (turn.at?.timeIntervalSince1970 ?? 0) >= s.workStart - 1,   // from this turn, not an earlier one
              let word = ClaudeWords.doneWord(forUUID: turn.uuid) else { return nil }
        return "\(word) for \(ClaudeWords.duration(ms: turn.durationMs))"
    }

    static func label(for tool: String) -> String {
        switch tool {
        case "": return "Thinking"
        case "Bash", "BashOutput", "KillShell": return "Running a command"
        case "Edit", "MultiEdit", "Write", "NotebookEdit": return "Editing files"
        case "Read": return "Reading files"
        case "Grep", "Glob", "LS": return "Searching the code"
        case "WebFetch", "WebSearch": return "Browsing the web"
        case "Task", "Agent": return "Running a subagent"
        case "TodoWrite": return "Planning"
        default: return tool.hasPrefix("mcp__") ? "Using a tool" : tool
        }
    }

    static func duration(_ s: Double) -> String {
        let s = Int(max(0, s))
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \(s % 3600 / 60)m"
    }
}

// MARK: - Spinner verbs (the mascot's own words, used when Claude Code's can't be read)

enum SpinnerVerbs {
    // Only words of similar width (about 65-86 pt at the title font), so the subtitle column
    // stays tight: no gap left by one very long word, no tiny ones that look lost.
    static let all = [
        "Forging", "Herding", "Stewing", "Brewing", "Ideating", "Crafting", "Honking",
        "Hustling", "Whirring", "Thinking", "Clauding", "Doodling", "Noodling", "Hatching",
        "Finagling", "Churning", "Shucking", "Puttering", "Tinkering", "Moseying", "Conjuring",
        "Mustering", "Wrangling", "Pondering", "Crunching", "Cogitating", "Marinating", "Simmering",
    ]
}

// MARK: - Views

final class MascotView: NSView {
    let model: StatusModel
    let compact: Bool
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?
    private var swallowTap = false
    /// Full bar only: show model / context / usage instead of the status text.
    var detailsUntil: Double = 0
    var showingDetails: Bool { !compact && CACurrentMediaTime() < detailsUntil }
    func toggleDetails() { detailsUntil = showingDetails ? 0 : CACurrentMediaTime() + 15 }

    init(model: StatusModel, compact: Bool) {
        self.model = model
        self.compact = compact
        super.init(frame: NSRect(x: 0, y: 0, width: compact ? 46 : MascotView.fullWidth, height: 30))
        wantsLayer = true
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.allowedTouchTypes = .direct
        hold.minimumPressDuration = 0.45
        addGestureRecognizer(hold)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Room for the page + the page switcher (112). The 15"/16" Touch Bar has 660 pt for apps; the 13" one
    /// (2008 px, not 2170) about 81 pt less, and the switcher buttons would be dropped if the page didn't shrink.
    /// Override with `defaults write com.dianussuqlain.claudebuddy pageWidth -float <pt>`.
    static let fullWidth: CGFloat = {
        if let w = UserDefaults.standard.object(forKey: "pageWidth") as? Double, w >= 300 { return CGFloat(w) }
        return smallTouchBar ? 455 : 540
    }()

    /// 13-inch MacBook Pros with a Touch Bar (2016-2022).
    static var smallTouchBar: Bool {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        let model = String(cString: buf)
        return ["MacBookPro13,2", "MacBookPro13,1", "MacBookPro14,2", "MacBookPro15,2", "MacBookPro15,4",
                "MacBookPro16,2", "MacBookPro16,3", "MacBookPro17,1", "Mac14,7"].contains(model)
    }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: compact ? 46 : Self.fullWidth, height: 30) }

    @objc private func tapped() {
        if swallowTap { swallowTap = false; return }   // the finger-up that ended a long press
        onTap?()
    }

    @objc private func held(_ g: NSPressGestureRecognizer) {
        guard g.state == .began else { return }
        swallowTap = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.swallowTap = false }
        onLongPress?()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        if showingDetails {
            Renderer.draw(c, bounds: NSRect(x: 0, y: 0, width: 46, height: bounds.height), scene: model.scene(), compact: true)
            let (d, l) = model.detailInfo()
            DetailsRenderer.draw(c, bounds: bounds, details: d, limits: l)
        } else {
            Renderer.draw(c, bounds: bounds, scene: model.scene(), compact: compact)
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate, NSMenuDelegate {
    let model = StatusModel()
    let trayId = NSTouchBarItem.Identifier("com.claudebuddy.tray")
    let mainId = NSTouchBarItem.Identifier("com.claudebuddy.main")
    let navId = NSTouchBarItem.Identifier("com.claudebuddy.nav")
    var bar: NSTouchBar?
    var trayView: MascotView!
    var fullView: MascotView!
    var statusItem: NSStatusItem!
    let menu = NSMenu()
    let menuAnimator = MenuBarAnimator()

    // Touch Bar pages: the mascot (status), "/" (slash commands) and stats, switched from the right of the bar.
    enum Page: Int { case status, commands, stats }
    private(set) var page: Page = .status
    let pageHost = NSView()
    let commandsPage = CommandsPage(frame: .zero)
    let today = TodayStats()
    var statsView: StatsView!
    var nav: NSSegmentedControl!
    static let navWidth: CGFloat = 112

    // The desktop mascot, the pop-out panel (Details / Commands / Stats) and Settings.
    var desktop: DesktopMascot!
    var popout: Popout!
    let settingsWindow = SettingsWindow()
    let welcome = WelcomeWindow()
    let toast = Toast()
    /// Setup isn't complete and Claude Code isn't connected: no mascot until the welcome window is done
    /// (the menu bar icon opens it).
    private(set) var holding = false
    private var loginLaunch = false

    var timer: Timer?
    private var timerInterval: Double = 0
    private var frameCount = 0
    private var lastHop = 0.0
    let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let desktopItem = NSMenuItem(title: "Show desktop mascot", action: nil, keyEquivalent: "")
    private let animateItem = NSMenuItem(title: "Animate menu bar mascot", action: nil, keyEquivalent: "")
    private let showBarItem = NSMenuItem(title: "Show on Touch Bar", action: nil, keyEquivalent: "")
    private let hideBarItem = NSMenuItem(title: "Hide from Touch Bar", action: nil, keyEquivalent: "")

    /// The bar, the Control Strip mascot and the screenshot watch are set up (Touch Bar mode on, awake).
    private(set) var touchBarActive = false
    private var trayAdded = false

    /// While any screenshot UI is on screen (⌘⇧3 thumbnail, ⌘⇧4 crosshair, ⌘⇧5 toolbar, ⌘⇧6),
    /// the bar steps aside so the Touch Bar shows the screenshot controls (Cancel, Options...).
    private var steppedAside = false
    private var lastScreenshotCheck = 0.0
    private static let screenshotApps: Set<String> = ["com.apple.screencaptureui", "com.apple.screencapture", "com.apple.Screenshot"]

    /// Checks window owners only (no window titles or contents, so no Screen Recording permission).
    private static func screenshotOnScreen() -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        return list.contains { w in
            let name = (w[kCGWindowOwnerName as String] as? String ?? "").lowercased()
            if name.contains("screencapture") || name == "screenshot" { return true }
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t else { return false }
            return screenshotApps.contains(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "")
        }
    }

    private func checkScreenshot() {
        let now = CACurrentMediaTime()
        guard now - lastScreenshotCheck > 0.4, let bar else { return }
        lastScreenshotCheck = now
        let on = Self.screenshotOnScreen()
        if on, !steppedAside {
            steppedAside = true
            PrivateTouchBar.minimize(bar)
        } else if !on, steppedAside {
            steppedAside = false
            if Settings.keepShowing { showBar() }
        }
    }

    /// Done with the welcome window, and still connected. `-skipSetup YES` (used only by tests/cpu.sh) pretends so.
    private var setupComplete: Bool {
        UserDefaults.standard.bool(forKey: "skipSetup") || (Settings.setupDone && Setup.live.isConnected())
    }

    /// Opened again while running (Finder, Launchpad, Spotlight): the welcome window or Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show(launchAction(setupComplete: setupComplete, loginLaunch: false, reopen: true))
        return false
    }

    private func show(_ a: LaunchAction) {
        switch a {
        case .nothing: break
        case .welcome: popout.close(); welcome.show()
        case .settings: openSettings()
        }
    }

    /// The menu bar icon shows while the mascot is awake, while setup is waiting, and while a window of ours is open
    /// (so it's clear the app is on even when "Only while Claude is running" would hide it).
    private func updateStatusVisibility() {
        statusItem.isVisible = !asleep || holding || welcome.isOpen || settingsWindow.isOpen
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        loginLaunch = LoginItem.launchedAtLogin()   // first, while the launch event is still the current one
        Renderer.fitTitleColumn(to: ClaudeWords.working)
        ClaudeWords.onChange = { Renderer.fitTitleColumn(to: ClaudeWords.working) }
        ClaudeWords.refresh()
        fullView = MascotView(model: model, compact: false)
        fullView.widthAnchor.constraint(equalToConstant: MascotView.fullWidth).isActive = true
        trayView = MascotView(model: model, compact: true)
        trayView.widthAnchor.constraint(equalToConstant: 46).isActive = true
        // Tap: jump to the app running Claude. Long-press: model / context / usage details.
        trayView.onTap = { [weak self] in self?.showBar() }
        trayView.onLongPress = { [weak self] in
            self?.showBar()
            self?.setPage(.status)
            self?.fullView.detailsUntil = CACurrentMediaTime() + 15
        }
        fullView.onTap = { [weak self] in self?.model.activateFocusApp() }
        fullView.onLongPress = { [weak self] in self?.fullView.toggleDetails() }
        setupPages()
        setupDesktop()
        setupMenuBar()
        settingsWindow.onResetPosition = { [weak self] in self?.desktop.resetPosition() }

        model.onMoodChange = { [weak self] m in self?.moodChanged(m) }
        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in
            self?.applySettings()
        }
        NSLog("Claude Buddy: desktop=%d menuBar=%d touchBar=%d (this Mac has a Touch Bar: %d)",
              Settings.desktopMode ? 1 : 0, Settings.menuBarMascot ? 1 : 0, Settings.touchBarMode ? 1 : 0, Settings.hasTouchBar ? 1 : 0)

        // Setup: new hook scripts after an update, the old LaunchAgent moved to a login item, the welcome window.
        Setup.live.refreshScriptsIfNeeded()
        LoginItem.migrateLegacy()
        settingsWindow.onVisibilityChange = { [weak self] in self?.updateStatusVisibility() }
        welcome.onVisibilityChange = { [weak self] in self?.updateStatusVisibility() }
        welcome.onDone = { [weak self] in
            guard let self else { return }
            self.holding = false
            self.checkForClaude()
            self.updateStatusVisibility()
        }
        // The mascots wait only while they couldn't work (not connected). Someone updating from a version without
        // the welcome window keeps their mascot; the window still shows once when the app is opened by hand.
        let complete = setupComplete
        holding = !complete && !Setup.live.isConnected()

        watchVisibility()
        model.tick()
        if holding || (Settings.onlyWithClaude && !ClaudePresence.isRunning()) {
            sleep()   // setup to finish, or started at login with no Claude around: stay out of sight
        } else {
            wake()
        }
        watchForClaude()
        if !UserDefaults.standard.bool(forKey: "skipSetup") {
            show(launchAction(setupComplete: complete, loginLaunch: loginLaunch, reopen: false))
        }
    }

    private func moodChanged(_ m: Mood) {
        startAnimating()   // frame rate follows the mood
        if m == .waiting {
            // Claude needs you: make it noticeable wherever the mascot is.
            desktop.view.hop()
            lastHop = CACurrentMediaTime()
            // Show it in the panel too, but never pull it away from a command search in progress.
            if popout.isOpen, popout.tab == .stats || (popout.tab == .commands && !popout.pinned) { popout.select(.details) }
        }
        guard touchBarActive, !steppedAside else { return }
        if Settings.keepShowing || (Settings.autoShow && m != .idle) { showBar() }
        if m == .waiting { setPage(.status) }   // show that, whatever page is up
    }

    // MARK: Settings

    /// Re-applies every setting (called whenever one changes).
    private func applySettings() {
        guard !asleep else { checkForClaude(); return }
        if Settings.touchBarMode != touchBarActive {
            Settings.touchBarMode ? enableTouchBar() : disableTouchBar()
        }
        if Settings.desktopMode {
            desktop.show()
            desktop.applySettings()
        } else {
            desktop.hide()
        }
        resetStatusIcon()
        startAnimating()
        checkForClaude()
    }

    @objc private func openSettings() {
        popout.close()
        settingsWindow.show()
    }

    // MARK: Touch Bar mode

    private func enableTouchBar() {
        if bar == nil {
            let b = NSTouchBar()
            b.delegate = self
            b.defaultItemIdentifiers = [mainId, navId]
            bar = b
        }
        if !trayAdded {
            let tray = NSCustomTouchBarItem(identifier: trayId)
            tray.view = trayView
            PrivateTouchBar.addSystemTrayItem(tray)
            trayAdded = true
        }
        PrivateTouchBar.setControlStripPresence(trayId, true)
        PrivateTouchBar.showCloseBox(false)   // no ✕: hide the bar from the menu bar icon instead
        touchBarActive = true
        showBar()
    }

    private func disableTouchBar() {
        if let bar { PrivateTouchBar.minimize(bar) }
        if trayAdded { PrivateTouchBar.setControlStripPresence(trayId, false) }
        touchBarActive = false
        steppedAside = false
    }

    // MARK: Desktop mascot and pop-out panel

    private func setupDesktop() {
        desktop = DesktopMascot(model: model)
        popout = Popout(model: model, today: today, mascotIcon: MenuBarMascot.still())
        popout.loadCommands = { [weak self] in self?.currentCommands() ?? [] }
        popout.onPick = { [weak self] cmd in self?.send(cmd, fromPanel: true) }
        popout.onSettings = { [weak self] in self?.openSettings() }

        desktop.onClick = { [weak self] in
            self?.popout.close()
            self?.model.activateFocusApp()
        }
        desktop.onMenu = { [weak self] in
            guard let self else { return }
            if self.popout.isOpen && self.popout.pinned {
                self.popout.close()
            } else {
                self.popout.open(self.popout.isOpen ? self.popout.tab : .details, anchor: self.desktop.anchor, pinned: true)
            }
        }
        desktop.onHover = { [weak self] inside in
            guard let self, inside, !self.popout.isOpen else { return }
            self.popout.open(.details, anchor: self.desktop.anchor, pinned: false)
        }
    }

    /// A hover peek closes once the mouse is on neither the mascot nor the panel.
    private var peekLeftAt: Double?
    private func closePeekIfLeft() {
        guard popout.isOpen, !popout.pinned else { peekLeftAt = nil; return }
        let p = NSEvent.mouseLocation
        if popout.contains(p) || desktop.view.hovering {
            peekLeftAt = nil
        } else if let t = peekLeftAt {
            if CACurrentMediaTime() - t > 0.35 { popout.close(); peekLeftAt = nil }
        } else {
            peekLeftAt = CACurrentMediaTime()
        }
    }

    @objc private func openPanel() {
        let anchor: CGRect
        if desktop.shown {
            anchor = desktop.anchor
            popout.open(.details, anchor: anchor, pinned: true)
        } else if let f = statusItem.button?.window?.frame {
            popout.open(.details, anchor: f, preferBelow: true, pinned: true)
        }
    }

    @objc private func toggleDesktop() { Settings.desktopMode.toggle() }
    @objc private func toggleAnimate() { Settings.menuBarMascot.toggle() }
    @objc private func resetPosition() {
        if !Settings.desktopMode { Settings.desktopMode = true }
        desktop.resetPosition()
    }

    // MARK: Only while Claude is running

    // MARK: Who can see the mascot (only drawn when someone can)

    private var screensAwake = true, sessionActive = true, screenLocked = false
    private var onBattery = Power.onBattery
    private var screenInUse: Bool { screensAwake && sessionActive && !screenLocked }
    private var desktopSeen: Bool { desktop.shown && desktop.panel.occlusionState.contains(.visible) }
    /// The menu bar is covered by a full-screen app (or hidden) when its window isn't visible.
    private var menuMascotSeen: Bool {
        Settings.menuBarMascot && (statusItem.button?.window?.occlusionState.contains(.visible) ?? false)
    }

    private func watchVisibility() {
        let ws = NSWorkspace.shared.notificationCenter
        let flags: [(Notification.Name, ReferenceWritableKeyPath<AppDelegate, Bool>, Bool)] = [
            (NSWorkspace.screensDidSleepNotification, \.screensAwake, false),
            (NSWorkspace.screensDidWakeNotification, \.screensAwake, true),
            (NSWorkspace.sessionDidResignActiveNotification, \.sessionActive, false),   // another user switched in
            (NSWorkspace.sessionDidBecomeActiveNotification, \.sessionActive, true),
        ]
        for (name, flag, value) in flags {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?[keyPath: flag] = value
                self?.startAnimating()
            }
        }
        let dnc = DistributedNotificationCenter.default()
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                self?.screenLocked = locked
                self?.startAnimating()
            }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil,
                                               queue: .main) { [weak self] n in
            guard let self, let w = n.object as? NSWindow,
                  w === self.desktop.panel || w === self.statusItem.button?.window else { return }
            self.startAnimating()
        }
        Power.watch { [weak self] in
            self?.onBattery = Power.onBattery
            self?.startAnimating()
        }
    }

    /// Show the mascot (desktop, menu bar, Touch Bar) only while the Claude app or Claude Code
    /// in a terminal is running. Otherwise everything is hidden and the animation stops.
    private(set) var asleep = false
    private var goneSince: Double?
    private var presenceTimer: Timer?

    private func watchForClaude() {
        // The Claude app opening or quitting is announced; Claude Code in a terminal is checked every 2 s.
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                if app?.bundleIdentifier == CommandCatalog.desktopBundleId { self?.checkForClaude() }
            }
        }
        presenceTimer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.checkForClaude() }
        RunLoop.main.add(presenceTimer!, forMode: .common)
    }

    private func checkForClaude() {
        if holding {
            guard Setup.live.isConnected() else { return }   // connected in the welcome window: the mascots can work
            holding = false
            updateStatusVisibility()
        }
        if !Settings.onlyWithClaude || ClaudePresence.isRunning() {
            goneSince = nil
            if asleep { wake() }
        } else if !asleep {
            // Wait a moment first, so quitting and restarting Claude doesn't make the mascot flicker.
            let now = CACurrentMediaTime()
            if let since = goneSince, now - since >= 3 { sleep() } else if goneSince == nil { goneSince = now }
        }
    }

    private func sleep() {
        asleep = true
        goneSince = nil
        if touchBarActive { disableTouchBar() }
        desktop.hide()
        popout.close()
        updateStatusVisibility()
        timer?.invalidate()
        timer = nil
        setPage(.status)
    }

    private func wake() {
        asleep = false
        ClaudeWords.refresh()   // Claude Code may have been updated while nothing was running
        statusItem.isVisible = true
        model.tick()
        if Settings.touchBarMode { enableTouchBar() }
        if Settings.desktopMode { desktop.show() }
        resetStatusIcon()
        startAnimating()
    }

    /// Seconds between frames. The animation is drawn from the clock, so a lower rate keeps its speed and only
    /// looks less smooth. Dragging and hovering run on mouse events, not on this timer.
    /// - Touch Bar: 30 fps (its animation is the point of it, and it has its own display).
    /// - Desktop and menu bar: 20 fps while Claude is busy, 8 fps for the slow idle breathe and blink,
    ///   and 8 fps on battery even while busy.
    /// - Twice a second when no mascot can be seen (none on, screen asleep or locked, all covered):
    ///   the status keeps updating, so the mascot is right when it shows again.
    static func frameInterval(touchBar: Bool, mascotSeen: Bool, busy: Bool, onBattery: Bool) -> Double {
        if touchBar { return 1.0 / 30 }
        if !mascotSeen { return 0.5 }
        return busy && !onBattery ? 1.0 / 20 : 1.0 / 8
    }

    private func startAnimating() {
        guard !asleep else { return }
        let interval = Self.frameInterval(touchBar: touchBarActive && screenInUse,
                                          mascotSeen: screenInUse && (desktopSeen || menuMascotSeen),
                                          busy: model.mood != .idle, onBattery: onBattery)
        if timer != nil, interval == timerInterval { return }
        timer?.invalidate()
        timerInterval = interval
        timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.frame() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func frame() {
        model.tick()
        frameCount += 1
        if touchBarActive {
            checkScreenshot()
            switch page {
            case .status: fullView.needsDisplay = true
            case .stats:
                today.refresh(ifOlderThan: 15)
                statsView.needsDisplay = true
            case .commands: break
            }
            trayView.needsDisplay = true
        }
        if model.mood == .waiting, CACurrentMediaTime() - lastHop > 6 {
            desktop.view.hop()   // keep nudging while Claude waits for you
            lastHop = CACurrentMediaTime()
        }
        if desktopSeen { desktop.tick() }
        // About 10 fps is plenty at menu bar size (every 3rd frame at 30 fps, every 2nd at 20, every one at 8).
        let every = timerInterval < 0.04 ? 3 : timerInterval < 0.1 ? 2 : 1
        if menuMascotSeen, menuAnimator.attached, frameCount % every == 0 {
            menuAnimator.show(model.scene())
        }
        if popout.isOpen {
            popout.refresh()
            closePeekIfLeft()
        }
    }

    // MARK: Touch Bar pages

    private func setupPages() {
        statsView = StatsView(model: model, today: today)
        commandsPage.onPick = { [weak self] cmd in self?.send(cmd, fromPanel: false) }
        pageHost.translatesAutoresizingMaskIntoConstraints = false
        pageHost.widthAnchor.constraint(equalToConstant: MascotView.fullWidth).isActive = true
        pageHost.heightAnchor.constraint(equalToConstant: 30).isActive = true
        for v in [fullView!, commandsPage, statsView!] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            pageHost.addSubview(v)
            NSLayoutConstraint.activate([
                v.leadingAnchor.constraint(equalTo: pageHost.leadingAnchor),
                v.trailingAnchor.constraint(equalTo: pageHost.trailingAnchor),
                v.topAnchor.constraint(equalTo: pageHost.topAnchor),
                v.bottomAnchor.constraint(equalTo: pageHost.bottomAnchor),
            ])
        }

        nav = NSSegmentedControl(labels: ["", "/", ""], trackingMode: .selectOne, target: self, action: #selector(navChanged(_:)))
        nav.setImage(MenuBarMascot.still(), forSegment: 0)
        if let chart = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "Stats") {
            nav.setImage(chart, forSegment: 2)
        } else {
            nav.setLabel("Stats", forSegment: 2)
        }
        nav.setLabel("/", forSegment: 1)
        nav.font = .systemFont(ofSize: 17, weight: .semibold)
        for i in 0..<3 { nav.setWidth((Self.navWidth - 8) / 3, forSegment: i) }
        nav.widthAnchor.constraint(equalToConstant: Self.navWidth).isActive = true
        setPage(.status)
    }

    func setPage(_ p: Page) {
        page = p
        fullView.isHidden = p != .status
        commandsPage.isHidden = p != .commands
        statsView.isHidden = p != .stats
        nav.selectedSegment = p.rawValue
        switch p {
        case .commands: commandsPage.setCommands(currentCommands())
        case .stats: today.refresh(ifOlderThan: 5)
        case .status: break
        }
    }

    @objc private func navChanged(_ sender: NSSegmentedControl) {
        setPage(Page(rawValue: sender.selectedSegment) ?? .status)
    }

    /// The commands for the session you'd be typing into (its app decides which built-ins apply).
    private func currentCommands() -> [SlashCommand] {
        let target = model.commandTarget()
        let desktop = target.app?.bundleIdentifier == CommandCatalog.desktopBundleId
            || (target.meta.count > 2 && target.meta[2] == CommandCatalog.desktopBundleId)
            // No terminal in the VS Code / Cursor extension panel or the Claude app: leave out terminal-only commands.
            || (target.meta.count > 7 && ["claude-vscode", "claude-desktop"].contains(target.meta[7]))
        let project = target.meta.count > 6 ? target.meta[6].split(separator: " ").map(String.init) : []
        return CommandCatalog.load(desktop: desktop, projectCommands: project)
    }

    /// Types "/name" into the app running Claude (bringing it forward first), and Return if that's on.
    /// `fromPanel`: sent from the pop-out panel (which closes first) rather than the Touch Bar.
    private func send(_ cmd: SlashCommand, fromPanel: Bool) {
        // The panel closes before anything else happens (it would cover the app being typed into, or
        // the permission prompt), so its messages go to a toast beside the mascot.
        if fromPanel { popout.close() }
        func say(_ m: String, _ s: Double = 3) {
            guard fromPanel else { commandsPage.toast(m, seconds: s); return }
            if desktop.shown {
                toast.show(m, anchor: desktop.anchor, below: false, seconds: s)
            } else if let f = statusItem.button?.window?.frame {
                toast.show(m, anchor: f, below: true, seconds: s)
            }
        }
        guard KeyTyper.allowed else {
            KeyTyper.requestAccess()
            say("Allow Claude Buddy in Settings → Privacy & Security → Accessibility, then try again", 6)
            return
        }
        guard let app = model.commandTarget().app else {
            say("No Claude session found. Start Claude first")
            return
        }
        let text = "/" + cmd.name, run = Settings.runCommands
        let name = app.localizedName ?? "Claude"
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != app.processIdentifier {
            app.bringToFront()
        }
        // Only type once that app is really in front, so keystrokes never land somewhere else.
        func attempt(_ n: Int) {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier {
                DispatchQueue.main.asyncAfter(deadline: .now() + (n == 0 ? 0 : 0.15)) {
                    KeyTyper.type(text, pressReturn: run) {
                        say(run ? "Ran \(text) in \(name)" : "Typed \(text) in \(name). Press Return to run it")
                    }
                }
            } else if n < 20 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { attempt(n + 1) }
            } else {
                say("Couldn't bring \(name) to the front. Click it, then try again")
            }
        }
        attempt(0)
    }

    @objc func showBar() {
        guard !asleep, touchBarActive, let bar else { return }
        PrivateTouchBar.present(bar, trayId: trayId)
    }
    @objc func hideBar() { if let bar { PrivateTouchBar.minimize(bar) } }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        switch id {
        case mainId: item.view = pageHost
        case navId: item.view = nav
        default: return nil
        }
        return item
    }

    // MARK: Menu bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.isVisible = true   // macOS remembers it hidden from the last time Claude wasn't running
        statusItem.button?.image = MenuBarMascot.still()
        statusItem.button?.imageScaling = .scaleProportionallyDown
        // Left click: the pop-out panel (or this menu while the desktop mascot is on). Right / ⌥ / ⌃ click: this menu.
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())
        for (item, sel) in [(desktopItem, #selector(toggleDesktop)), (animateItem, #selector(toggleAnimate)),
                            (showBarItem, #selector(showBar)), (hideBarItem, #selector(hideBar))] {
            item.action = sel
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(withTitle: "Details, Commands & Stats", action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reset desktop mascot position", action: #selector(resetPosition), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let previewMenu = NSMenu()
        for (title, m) in [("Idle", Mood.idle), ("Building", .working), ("Needs you", .waiting), ("Done + flag", .done)] {
            let it = previewMenu.addItem(withTitle: title, action: #selector(preview(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = m.rawValue
        }
        let p = menu.addItem(withTitle: "Preview animation", action: nil, keyEquivalent: "")
        menu.setSubmenu(previewMenu, for: p)
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Claude Buddy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    /// Still icon, or a fixed-width slot for the animated one (a fixed width means swapping the
    /// image never makes the menu bar lay itself out again, which is most of the cost).
    private func resetStatusIcon() {
        guard let button = statusItem.button else { return }
        if Settings.menuBarMascot {
            statusItem.length = MenuBarMascot.size.width + 6
            menuAnimator.attach(to: button)
            menuAnimator.show(model.scene())
        } else {
            menuAnimator.detach()
            statusItem.length = NSStatusItem.variableLength
            button.image = MenuBarMascot.still()
        }
    }

    @objc private func statusClicked() {
        let e = NSApp.currentEvent
        let menuClick = e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true || e?.modifierFlags.contains(.control) == true
        if holding && !menuClick {
            welcome.show()   // setup isn't finished: that comes first
        } else if menuClick || desktop.shown {
            popout.close()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)   // opens the menu, then hand clicks back to this action
            statusItem.menu = nil
        } else if popout.isOpen {
            popout.close()
        } else if let f = statusItem.button?.window?.frame {
            popout.open(.details, anchor: f, preferBelow: true, pinned: true)
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        let s = model.scene()
        statusLine.title = "\(s.title.trimmingCharacters(in: CharacterSet(charactersIn: "."))) — \(s.subtitle)"
        desktopItem.state = Settings.desktopMode ? .on : .off
        animateItem.state = Settings.menuBarMascot ? .on : .off
        showBarItem.isHidden = !touchBarActive
        hideBarItem.isHidden = !touchBarActive
    }

    @objc private func preview(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let m = Mood(rawValue: raw) else { return }
        showBar()
        setPage(.status)
        model.startPreview(m)
    }
}

extension NSRunningApplication {
    /// Brings this app and all its windows to the front. macOS 13 also needs "ignoring other apps"; macOS 14 and
    /// later ignore that option (it is deprecated there), so it is added only on 13, by its value (1 << 1), which
    /// keeps the build free of deprecation warnings.
    func bringToFront() {
        var options: NSApplication.ActivationOptions = [.activateAllWindows]
        if #unavailable(macOS 14) { options.insert(NSApplication.ActivationOptions(rawValue: 1 << 1)) }
        activate(options: options)
    }
}
