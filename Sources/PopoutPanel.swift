import Cocoa

// MARK: - Pop-out panel: Details, Commands and Stats next to the desktop or menu bar mascot

/// A label-over-value chip, as on the Touch Bar pages.
struct Chip {
    var label: String
    var value: String
    var gauge: Double? = nil
    var dim = false
}

enum ChipLists {
    /// What the Touch Bar's long press shows: model, context, plan limits, project.
    static func details(_ d: SessionDetails?, _ l: Limits?) -> [Chip] {
        guard let d, d != SessionDetails() else { return [] }
        var out: [Chip] = []
        if !d.model.isEmpty { out.append(Chip(label: d.effort.isEmpty ? "MODEL" : "MODEL · \(d.effort.uppercased())", value: d.modelName)) }
        if d.contextTokens > 0 { out.append(context(d, l)) }
        if let used = l?.fiveHour, let reset = l?.fiveReset { out.append(limit("5 HOURS", used, reset)) }
        if let used = l?.week, let reset = l?.weekReset { out.append(limit("WEEK", used, reset)) }
        if !d.project.isEmpty { out.append(Chip(label: "PROJECT", value: d.project + (d.branch.isEmpty ? "" : " (\(d.branch))"))) }
        return out
    }

    /// What the Touch Bar's Stats page shows.
    static func stats(account a: ClaudeAccount?, usage u: AccountUsage?, details d: SessionDetails?, limits l: Limits?,
                      today t: TodayStats.Totals) -> [Chip] {
        var out: [Chip] = []
        if let a {
            out.append(Chip(label: a.plan.isEmpty ? "ACCOUNT" : "ACCOUNT · \(a.plan.uppercased())", value: a.name))
        } else {
            out.append(Chip(label: "ACCOUNT", value: "logged out", dim: true))
        }
        if let u {
            if let used = u.fiveHour, let reset = u.fiveReset { out.append(limit("5 HOURS", used, reset)) }
            if let used = u.week, let reset = u.weekReset { out.append(limit("WEEK", used, reset)) }
            let age = Date().timeIntervalSince(u.at)
            if age > Limits.freshFor { out.append(Chip(label: "AS OF", value: StatsRenderer.ago(age), dim: true)) }
        } else {
            out.append(Chip(label: "PLAN USAGE", value: "send a prompt in Terminal", dim: true))
        }
        if let d, d.contextTokens > 0 { out.append(context(d, l)) }
        out.append(Chip(label: "TOKENS TODAY", value: compactTokens(t.tokens)))
        out.append(Chip(label: "PROMPTS", value: "\(t.prompts)"))
        out.append(Chip(label: "SESSIONS", value: "\(t.sessions)"))
        return out
    }

    private static func context(_ d: SessionDetails, _ l: Limits?) -> Chip {
        if let limit = l?.contextLimit {
            return Chip(label: "CONTEXT", value: "\(compactTokens(d.contextTokens))/\(compactTokens(limit))",
                        gauge: Double(d.contextTokens) / Double(limit))
        }
        return Chip(label: "CONTEXT", value: compactTokens(d.contextTokens))
    }

    private static func limit(_ name: String, _ used: Double, _ reset: Double) -> Chip {
        Chip(label: "\(name) ↻\(DetailsRenderer.resetIn(reset))", value: "\(Int(used.rounded()))%", gauge: used / 100)
    }
}

/// Draws chips left to right, wrapping onto new rows.
enum ChipFlow {
    static let labelFont = NSFont.systemFont(ofSize: 9.5, weight: .semibold)
    static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
    static let rowHeight: CGFloat = 38

    static func width(_ ch: Chip, max maxW: CGFloat) -> CGFloat {
        let w = DetailsRenderer.width
        let gw: CGFloat = ch.gauge == nil ? 0 : max(44, w(ch.label, labelFont) - w(ch.value, valueFont) - 6)
        return min(maxW, ceil(max(w(ch.label, labelFont), (ch.gauge == nil ? 0 : gw + 6) + w(ch.value, valueFont))))
    }

    static func draw(_ c: CGContext, chips: [Chip], in r: CGRect) {
        var x = r.minX, y = r.minY
        for ch in chips {
            let cw = width(ch, max: r.width)
            if x > r.minX, x + cw > r.maxX { x = r.minX; y += rowHeight }
            guard y + rowHeight <= r.maxY + 4 else { return }
            let gw = ch.gauge == nil ? 0 : max(44, DetailsRenderer.width(ch.label, labelFont) - DetailsRenderer.width(ch.value, valueFont) - 6)
            DetailsRenderer.text(ch.label, labelFont, NSColor(white: 1, alpha: 0.5), at: NSPoint(x: x, y: y), maxWidth: cw)
            if let g = ch.gauge { DetailsRenderer.gauge(c, x: x, y: y + 20, pct: g, width: gw) }
            let vx = x + (ch.gauge == nil ? 0 : gw + 6)
            DetailsRenderer.text(ch.value, valueFont, NSColor(white: 1, alpha: ch.dim ? 0.55 : 1), at: NSPoint(x: vx, y: y + 14), maxWidth: r.maxX - vx)
            x += cw + 22
        }
    }
}

/// The Details and Stats tabs: a status line, then chips.
final class InfoTabView: NSView {
    var header: (String, String) = ("", "")
    var chips: [Chip] = []
    var empty = ""
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let inner = bounds.insetBy(dx: 14, dy: 10)
        var top = inner.minY
        if !header.0.isEmpty {
            let s = NSMutableAttributedString(string: header.0, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: NSColor.white])
            if !header.1.isEmpty {
                s.append(NSAttributedString(string: "  " + header.1, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor(white: 1, alpha: 0.6)]))
            }
            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byTruncatingTail
            s.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: s.length))
            s.draw(with: NSRect(x: inner.minX, y: top, width: inner.width, height: 18), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            top += 28
        }
        if chips.isEmpty {
            DetailsRenderer.text(empty, NSFont.systemFont(ofSize: 12), NSColor(white: 1, alpha: 0.6), at: NSPoint(x: inner.minX, y: top))
        } else {
            ChipFlow.draw(c, chips: chips, in: CGRect(x: inner.minX, y: top, width: inner.width, height: inner.maxY - top))
        }
    }
}

// MARK: Commands tab

enum CommandFilter {
    /// Commands whose name contains `query` (case-insensitive); names starting with it come first.
    static func filter(_ list: [SlashCommand], _ query: String) -> [SlashCommand] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !q.isEmpty else { return list }
        let hits = list.filter { $0.name.lowercased().contains(q) }
        return hits.filter { $0.name.lowercased().hasPrefix(q) } + hits.filter { !$0.name.lowercased().hasPrefix(q) }
    }
}

/// Wrapping rows of command chips; click one to send it.
final class CommandFlowView: NSView {
    var commands: [SlashCommand] = [] { didSet { relayout() } }
    var onPick: ((SlashCommand) -> Void)?
    private var frames: [CGRect] = []
    private var hover: Int?
    private static let font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
    override var isFlipped: Bool { true }

    static func color(_ k: SlashCommand.Kind) -> NSColor {
        switch k {
        case .builtin: return .white
        case .project: return NSColor(srgbRed: 0.95, green: 0.76, blue: 0.31, alpha: 1)   // gold
        case .user: return NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)      // Claude clay
        case .plugin: return NSColor(srgbRed: 0.44, green: 0.72, blue: 0.91, alpha: 1)    // sky
        }
    }

    func relayout() {
        let maxW = max(100, (enclosingScrollView?.contentSize.width ?? bounds.width) - 4)
        var x: CGFloat = 0, y: CGFloat = 0
        frames = commands.map { cmd in
            let w = min(maxW, ceil(DetailsRenderer.width("/" + cmd.name, Self.font)) + 18)
            if x > 0, x + w > maxW { x = 0; y += 28 }
            defer { x += w + 6 }
            return CGRect(x: x, y: y, width: w, height: 22)
        }
        setFrameSize(NSSize(width: maxW, height: max((frames.last?.maxY ?? 0) + 4, enclosingScrollView?.contentSize.height ?? 0)))
        needsDisplay = true
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, f) in frames.enumerated() where f.intersects(dirtyRect) {
            NSColor(white: 1, alpha: i == hover ? 0.26 : 0.13).setFill()
            NSBezierPath(roundedRect: f, xRadius: 6, yRadius: 6).fill()
            let cmd = commands[i]
            let s = NSMutableAttributedString(string: "/", attributes: [.font: Self.font, .foregroundColor: NSColor(white: 1, alpha: 0.45)])
            s.append(NSAttributedString(string: cmd.name, attributes: [.font: Self.font, .foregroundColor: Self.color(cmd.kind)]))
            s.draw(with: f.insetBy(dx: 9, dy: 3), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        }
    }

    private func index(at e: NSEvent) -> Int? {
        let p = convert(e.locationInWindow, from: nil)
        return frames.firstIndex { $0.contains(p) }
    }
    override func mouseMoved(with e: NSEvent) {
        let h = index(at: e)
        if h != hover { hover = h; needsDisplay = true }
    }
    override func mouseExited(with e: NSEvent) { hover = nil; needsDisplay = true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with e: NSEvent) {
        if let i = index(at: e), i < commands.count { onPick?(commands[i]) }
    }
}

// MARK: The panel

final class PopoutWindow: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }     // so the search field can take typing
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

final class Popout: NSObject, NSSearchFieldDelegate, NSWindowDelegate {
    enum Tab: Int { case details, commands, stats }
    static let size = CGSize(width: 400, height: 200)

    let model: StatusModel
    let today: TodayStats
    let window: PopoutWindow
    private(set) var tab: Tab = .details
    /// Opened on purpose (click, right-click, menu bar) rather than by hovering.
    private(set) var pinned = false
    var isOpen: Bool { window.isVisible }
    var onPick: ((SlashCommand) -> Void)?
    var onSettings: (() -> Void)?
    var loadCommands: (() -> [SlashCommand])?

    private let tabs: NSSegmentedControl
    private let info = InfoTabView()
    private let commandsBox = NSView()
    private let search = NSSearchField()
    private let flow = CommandFlowView()
    private let scroll = NSScrollView()
    private var allCommands: [SlashCommand] = []
    private var clickMonitor: Any?
    private var lastInfo = 0.0

    init(model: StatusModel, today: TodayStats, mascotIcon: NSImage) {
        self.model = model
        self.today = today
        window = PopoutWindow(contentRect: CGRect(origin: .zero, size: Self.size),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        tabs = NSSegmentedControl(labels: ["", "/", ""], trackingMode: .selectOne, target: nil, action: nil)
        super.init()

        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isFloatingPanel = true
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.onEscape = { [weak self] in self?.close() }
        window.delegate = self

        let bg = NSVisualEffectView(frame: CGRect(origin: .zero, size: Self.size))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.appearance = NSAppearance(named: .darkAqua)
        bg.wantsLayer = true
        bg.layer?.cornerRadius = 14
        bg.layer?.masksToBounds = true
        window.contentView = bg

        tabs.target = self
        tabs.action = #selector(tabChanged)
        tabs.setImage(mascotIcon, forSegment: 0)
        tabs.setToolTip("Details", forSegment: 0)
        tabs.setToolTip("Slash commands", forSegment: 1)
        tabs.setToolTip("Stats", forSegment: 2)
        if let chart = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "Stats") {
            tabs.setImage(chart, forSegment: 2)
        } else {
            tabs.setLabel("Stats", forSegment: 2)
        }
        tabs.font = .systemFont(ofSize: 14, weight: .semibold)
        for i in 0..<3 { tabs.setWidth(44, forSegment: i) }
        tabs.frame = CGRect(x: 12, y: Self.size.height - 36, width: 140, height: 26)

        let gear = NSButton(image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings") ?? NSImage(),
                            target: self, action: #selector(settingsTapped))
        gear.isBordered = false
        gear.toolTip = "Settings"
        gear.frame = CGRect(x: Self.size.width - 36, y: Self.size.height - 34, width: 24, height: 22)
        gear.contentTintColor = NSColor(white: 1, alpha: 0.7)

        let content = CGRect(x: 0, y: 0, width: Self.size.width, height: Self.size.height - 42)
        info.frame = content
        commandsBox.frame = content
        search.frame = CGRect(x: 12, y: content.height - 28, width: content.width - 24, height: 24)
        search.placeholderString = "Search commands"
        search.delegate = self
        search.focusRingType = .none
        scroll.frame = CGRect(x: 12, y: 8, width: content.width - 24, height: content.height - 42)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = flow
        flow.onPick = { [weak self] cmd in self?.onPick?(cmd) }
        commandsBox.addSubview(search)
        commandsBox.addSubview(scroll)

        for v in [info, commandsBox, tabs, gear] as [NSView] { bg.addSubview(v) }
        select(.details)
    }

    // MARK: Open / close

    /// Opens next to `anchor` (screen coordinates). `pinned`: stays until a click elsewhere or Escape.
    func open(_ t: Tab, anchor: CGRect, preferBelow: Bool = false, pinned pin: Bool) {
        let screen = (NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main)?.visibleFrame ?? .zero
        window.setFrame(Placement.popout(anchor: anchor, size: Self.size, screen: screen, preferBelow: preferBelow), display: false)
        select(t)
        if pin { self.pin() } else { pinned = false }
        refresh(force: true)
        window.orderFrontRegardless()
        if pin { window.makeKey() }
    }

    /// Turns a hover peek into a panel that stays.
    func pin() {
        pinned = true
        guard clickMonitor == nil else { return }
        // Clicks in other apps close it (clicks in our own windows are handled where they land).
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.close()
        }
    }

    func close() {
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        pinned = false
        search.stringValue = ""
        window.orderOut(nil)
    }

    func contains(_ p: CGPoint) -> Bool { isOpen && window.frame.contains(p) }

    // MARK: Tabs

    func select(_ t: Tab) {
        tab = t
        tabs.selectedSegment = t.rawValue
        info.isHidden = t == .commands
        commandsBox.isHidden = t != .commands
        if t == .commands {
            allCommands = loadCommands?() ?? []
            applyFilter()
            if isOpen { window.makeKey(); pin() }
            window.makeFirstResponder(search)
        } else if t == .stats {
            today.refresh(ifOlderThan: 5)
        }
        refresh(force: true)
    }

    @objc private func tabChanged() { select(Tab(rawValue: tabs.selectedSegment) ?? .details); pin() }
    @objc private func settingsTapped() { close(); onSettings?() }

    func controlTextDidChange(_ obj: Notification) { applyFilter() }

    private func applyFilter() {
        flow.commands = CommandFilter.filter(allCommands, search.stringValue)
        flow.scroll(.zero)
    }

    /// Return in the search field sends the first match; Escape clears the search, then closes the panel
    /// (the search field would otherwise keep Escape to itself).
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)), let first = flow.commands.first {
            onPick?(first)
            return true
        }
        if sel == #selector(NSResponder.cancelOperation(_:)) {
            if search.stringValue.isEmpty { close() } else { search.stringValue = ""; applyFilter() }
            return true
        }
        return false
    }

    /// Clicking into a hover peek (to type a search, say) keeps it open.
    func windowDidBecomeKey(_ notification: Notification) { if isOpen { pin() } }

    /// Redraws the Details or Stats tab (twice a second is plenty for numbers that change slowly).
    func refresh(force: Bool = false) {
        guard isOpen || force, tab != .commands else { return }
        let now = CACurrentMediaTime()
        guard force || now - lastInfo >= 0.5 else { return }
        lastInfo = now
        let s = model.scene()
        let (d, l) = model.detailInfo()
        info.header = (s.title, s.subtitle)
        if tab == .details {
            info.chips = ChipLists.details(d, l)
            info.empty = "No details for this session yet"
        } else {
            today.refresh(ifOlderThan: 15)
            info.chips = ChipLists.stats(account: ClaudeAccount.current(), usage: model.accountUsage(), details: d, limits: l, today: today.totals)
            info.empty = ""
        }
        info.needsDisplay = true
    }
}

// MARK: Toast (results of commands sent from the panel, which has closed by then)

/// A short message next to the mascot (desktop or menu bar), for a few seconds. Clicks pass through it.
final class Toast {
    private let window: NSPanel
    private let label = NSTextField(labelWithString: "")
    private var token = 0

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        let bg = NSView()
        bg.wantsLayer = true
        bg.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.9).cgColor
        bg.layer?.cornerRadius = 10
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingTail
        bg.addSubview(label)
        window.contentView = bg
    }

    /// Shows `message` beside `anchor` (screen coordinates); `below` for the menu bar.
    func show(_ message: String, anchor: CGRect, below: Bool, seconds: Double = 3) {
        token += 1
        let mine = token
        label.stringValue = message
        let w = min(420, ceil(label.intrinsicContentSize.width) + 24), h: CGFloat = 30
        let screen = (NSScreen.screens.first { $0.frame.intersects(anchor) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let f = Placement.popout(anchor: anchor, size: CGSize(width: w, height: h), screen: screen, preferBelow: below)
        window.setFrame(f, display: false)
        label.frame = CGRect(x: 12, y: (h - 16) / 2 - 1, width: w - 24, height: 16)
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.token == mine else { return }
            self.window.orderOut(nil)
        }
    }
}
