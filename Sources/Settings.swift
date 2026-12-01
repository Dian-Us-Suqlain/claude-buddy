import Cocoa

// MARK: - Settings (every preference in one place)

/// Preferences, stored in UserDefaults. Any change posts `Settings.changed`, and the app re-applies them.
/// Older keys (`onlyWithClaude`, `runCommands`, `keepShowing`, `autoShow`) keep their names.
enum Settings {
    static let changed = Notification.Name("ClaudeBuddySettingsChanged")
    /// Swappable so the checks in tests/ never touch the real preferences.
    static var store: UserDefaults = .standard
    /// Overrides the Mac model for the checks in tests/.
    static var modelOverride: String?

    private static func bool(_ key: String, _ def: Bool) -> Bool { store.object(forKey: key) as? Bool ?? def }
    private static func set(_ key: String, _ v: Any?) {
        store.set(v, forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: Touch Bar detection

    /// MacBook Pros with a Touch Bar (2016-2022).
    static let touchBarModels: Set<String> = [
        "MacBookPro13,2", "MacBookPro13,3", "MacBookPro14,2", "MacBookPro14,3",
        "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
        "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4",
        "MacBookPro17,1", "Mac14,7",
    ]

    static var hwModel: String {
        if let m = modelOverride { return m }
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }

    static func isTouchBarModel(_ model: String) -> Bool { touchBarModels.contains(model) }

    /// `defaults write com.dianussuqlain.claudebuddy forceTouchBar -bool YES` for a Mac not in the list.
    static var hasTouchBar: Bool { bool("forceTouchBar", false) || isTouchBarModel(hwModel) }

    // MARK: Where the mascot shows

    /// On the Touch Bar (only possible on a Mac that has one).
    static var touchBarMode: Bool {
        get { hasTouchBar && bool("touchBarMode", true) }
        set { set("touchBarMode", newValue) }
    }
    /// The floating mascot on the desktop.
    static var desktopMode: Bool {
        get { bool("desktopMode", !hasTouchBar) }
        set { set("desktopMode", newValue) }
    }
    /// The animated mascot in the menu bar (off: the still icon).
    static var menuBarMascot: Bool {
        get { bool("menuBarMascot", !hasTouchBar) }
        set { set("menuBarMascot", newValue) }
    }

    // MARK: Desktop mascot

    enum Size: String, CaseIterable {
        case small, medium, large
        var title: String { rawValue.capitalized }
        /// Height of the mascot itself, in points.
        var mascotHeight: CGFloat {
            switch self { case .small: return 60; case .medium: return 80; case .large: return 120 }
        }
    }
    static var desktopSize: Size {
        get { Size(rawValue: store.string(forKey: "desktopSize") ?? "") ?? .medium }
        set { set("desktopSize", newValue.rawValue) }
    }
    static var showStateLabel: Bool {
        get { bool("showStateLabel", true) }
        set { set("showStateLabel", newValue) }
    }
    /// Float over full-screen apps too.
    static var overFullScreen: Bool {
        get { bool("desktopOverFullScreen", true) }
        set { set("desktopOverFullScreen", newValue) }
    }

    /// Saved position (bottom-left corner of the window), per display.
    static func desktopOrigin(display: String) -> CGPoint? {
        guard let s = store.string(forKey: "desktopOrigin.\(display)") else { return nil }
        let p = s.split(separator: ",").compactMap { Double($0) }
        return p.count == 2 ? CGPoint(x: p[0], y: p[1]) : nil
    }
    static func setDesktopOrigin(_ p: CGPoint?, display: String) {
        store.set(p.map { "\(Int($0.x)),\(Int($0.y))" }, forKey: "desktopOrigin.\(display)")   // no notification: nothing to re-apply
    }
    static func resetDesktopOrigins() {
        for key in store.dictionaryRepresentation().keys where key.hasPrefix("desktopOrigin.") || key == "desktopDisplay" {
            store.removeObject(forKey: key)
        }
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: Behaviour (same keys as Touchbar Claude)

    /// Show only while the Claude app or Claude Code in a terminal is running.
    static var onlyWithClaude: Bool {
        get { bool("onlyWithClaude", true) }
        set { set("onlyWithClaude", newValue) }
    }
    /// The welcome window was finished with Done (setup is complete while this is on and the hooks are still there).
    static var setupDone: Bool {
        get { bool("setupDone", false) }
        set { set("setupDone", newValue) }
    }
    /// Press Return after typing a command (off: it's typed and you press Return yourself).
    static var runCommands: Bool {
        get { bool("runCommands", false) }
        set { set("runCommands", newValue) }
    }
    /// Touch Bar: bring the bar back on every status change, Ready included.
    static var keepShowing: Bool {
        get { bool("keepShowing", true) }
        set { set("keepShowing", newValue) }
    }
    /// Touch Bar: pop up when the status changes.
    static var autoShow: Bool {
        get { bool("autoShow", true) }
        set { set("autoShow", newValue) }
    }
}

// MARK: - Placement (pure geometry, checked in tests/)

enum Placement {
    /// Where the desktop mascot goes: its saved spot if that is still fully on a screen,
    /// else the bottom-right corner of the main screen's usable area (above the Dock).
    static func desktopOrigin(saved: CGPoint?, size: CGSize, screens: [CGRect], main: CGRect) -> CGPoint {
        if let p = saved {
            let r = CGRect(origin: p, size: size)
            // Mostly on some screen (allow a little overhang so it can sit snug against an edge).
            if screens.contains(where: { $0.intersection(r).width >= size.width * 0.6 && $0.intersection(r).height >= size.height * 0.6 }) {
                return p
            }
        }
        return CGPoint(x: main.maxX - size.width - 16, y: main.minY + 12)
    }

    /// The pop-out panel next to `anchor` (the mascot's frame): left, right, above, then below,
    /// whichever first fits on `screen`, then nudged fully onto it.
    static func popout(anchor: CGRect, size: CGSize, screen: CGRect, preferBelow: Bool = false) -> CGRect {
        let gap: CGFloat = 8
        let left = CGRect(x: anchor.minX - gap - size.width, y: anchor.midY - size.height / 2, width: size.width, height: size.height)
        let right = CGRect(x: anchor.maxX + gap, y: left.minY, width: size.width, height: size.height)
        let above = CGRect(x: anchor.midX - size.width / 2, y: anchor.maxY + gap, width: size.width, height: size.height)
        let below = CGRect(x: anchor.midX - size.width / 2, y: anchor.minY - gap - size.height, width: size.width, height: size.height)
        let order = preferBelow ? [below, left, right, above] : [left, right, above, below]
        let pick = order.first { screen.contains($0) } ?? order.first { screen.minX <= $0.minX && $0.maxX <= screen.maxX } ?? order[0]
        return clamp(pick, into: screen)
    }

    static func clamp(_ r: CGRect, into s: CGRect) -> CGRect {
        var r = r
        r.origin.x = min(max(r.minX, s.minX), s.maxX - r.width)
        r.origin.y = min(max(r.minY, s.minY), s.maxY - r.height)
        return r
    }
}
