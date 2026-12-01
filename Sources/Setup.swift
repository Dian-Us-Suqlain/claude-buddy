import Cocoa
import ServiceManagement

// MARK: - Setup: connecting to Claude Code, the Claude checks, and start at login

/// Everything the welcome window, Settings and `install.sh` need to set Claude Buddy up.
/// Works on a home folder given to it, so the checks in tests/ run it on a scratch folder, never the real ~/.claude.
struct Setup {
    /// The home folder whose `.claude` is set up.
    var home: URL
    /// Where the hook scripts that get installed are (the app's `Contents/Resources/hooks`).
    var bundledHooks: URL
    /// `~/.claude.json` (or the one in `CLAUDE_CONFIG_DIR`), where Claude Code keeps who is logged in.
    var claudeJSON: URL
    /// Whether the original Touchbar Claude is installed or running: it shares the hooks, so they're kept.
    var touchbarClaudePresent: () -> Bool

    static let hookScripts = ["claudebar-hook.sh", "claudebar-statusline.sh"]
    static let hookMarker = "claudebar-hook"
    static let statusMarker = "claudebar"

    /// The seven hooks, in Claude Code's words: event, matcher, and the state the hook script records.
    static let wanted: [(event: String, matcher: String?, state: String)] = [
        ("SessionStart", nil, "idle"),
        ("UserPromptSubmit", nil, "working"),
        ("PreToolUse", "*", "working"),
        ("PostToolUse", "*", "working"),
        ("Notification", "permission_prompt", "waiting"),
        ("Stop", nil, "done"),
        ("SessionEnd", nil, "end"),
    ]
    static func hookCommand(_ state: String) -> String { #""$HOME/.claude/claudebar/claudebar-hook.sh" "# + state }
    static let statusCommand = #""$HOME/.claude/claudebar/claudebar-statusline.sh""#

    var claudeDir: URL { home.appendingPathComponent(".claude") }
    var hookDir: URL { claudeDir.appendingPathComponent("claudebar") }
    /// `settings.json`, following a symbolic link (dotfiles), so writing it never replaces the link with a file.
    var settingsURL: URL { claudeDir.appendingPathComponent("settings.json").resolvingSymlinksInPath() }
    var backupURL: URL { claudeDir.appendingPathComponent("settings.json.claudebar-backup") }

    /// The real one, for the running app and its command-line modes.
    static var live: Setup {
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        return Setup(home: FileManager.default.homeDirectoryForCurrentUser,
                     bundledHooks: resources.appendingPathComponent("hooks"),
                     claudeJSON: ClaudeAccount.configURL,
                     touchbarClaudePresent: {
                         let agent = FileManager.default.homeDirectoryForCurrentUser
                             .appendingPathComponent("Library/LaunchAgents/com.touchbarclaude.app.plist")
                         return FileManager.default.fileExists(atPath: agent.path)
                             || NSWorkspace.shared.runningApplications.contains { $0.executableURL?.lastPathComponent == "TouchbarClaude" }
                     })
    }

    enum Failure: Error, CustomStringConvertible {
        case unreadableSettings(String), missingScripts(String), write(String)
        var description: String {
            switch self {
            case .unreadableSettings(let p): return "\(p) isn't valid JSON, so it was left as it is. Fix it, then connect again."
            case .missingScripts(let p): return "The hook scripts aren't in \(p). Build the app again with ./build.sh."
            case .write(let m): return m
            }
        }
    }

    // MARK: settings.json

    /// The parsed settings (empty when there's no file). Throws when the file is there but isn't a JSON object,
    /// so a file the person broke by hand is never overwritten.
    func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        guard let data = try? Data(contentsOf: settingsURL),
              let o = (data.isEmpty ? [:] : try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw Failure.unreadableSettings(settingsURL.path)
        }
        return o
    }

    /// Pretty-printed, keys sorted (JSONSerialization can't keep the file's own order), slashes left as they are.
    func writeSettings(_ s: [String: Any]) throws {
        do {
            var data = try JSONSerialization.data(withJSONObject: s, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            data.append(0x0A)
            try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: settingsURL, options: .atomic)
        } catch {
            throw Failure.write("Couldn't write \(settingsURL.path): \(error.localizedDescription)")
        }
    }

    private func backUp() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: settingsURL.path) else { return }
        try? fm.removeItem(at: backupURL)
        try? fm.copyItem(at: settingsURL, to: backupURL)
    }

    private static func isOurs(_ group: Any) -> Bool {
        let hooks = (group as? [String: Any])?["hooks"] as? [[String: Any]] ?? []
        return hooks.contains { ($0["command"] as? String ?? "").contains(hookMarker) }
    }

    // MARK: Connect / disconnect

    struct Connected { var statusLineTaken: Bool }

    /// Copies the hook scripts to ~/.claude/claudebar and adds the seven hooks and the status line to settings.json.
    /// Other hooks are kept; an earlier Claude Buddy entry is replaced; a status line that isn't ours is left alone.
    @discardableResult
    func connect() throws -> Connected {
        var s = try readSettings()
        try installScripts()
        backUp()
        var hooks = s["hooks"] as? [String: Any] ?? [:]
        for w in Self.wanted {
            var groups = (hooks[w.event] as? [Any] ?? []).filter { !Self.isOurs($0) }
            var g: [String: Any] = ["hooks": [["type": "command", "command": Self.hookCommand(w.state), "timeout": 5]]]
            if let m = w.matcher { g["matcher"] = m }
            groups.append(g)
            hooks[w.event] = groups
        }
        s["hooks"] = hooks
        var taken = false
        if let line = s["statusLine"] as? [String: Any] {
            taken = !((line["command"] as? String ?? "").contains(Self.statusMarker))
        } else if s["statusLine"] != nil {
            taken = true
        } else {
            s["statusLine"] = ["type": "command", "command": Self.statusCommand]
        }
        try writeSettings(s)
        return Connected(statusLineTaken: taken)
    }

    enum Disconnected: Equatable { case removed, keptForTouchbarClaude }

    /// Removes only Claude Buddy's hooks, status line and ~/.claude/claudebar. Kept while the original Touchbar
    /// Claude is there, since it uses them too. A missing settings.json is fine.
    @discardableResult
    func disconnect() throws -> Disconnected {
        if touchbarClaudePresent() { return .keptForTouchbarClaude }
        var s = try readSettings()
        if !s.isEmpty {
            backUp()
            var hooks = s["hooks"] as? [String: Any] ?? [:]
            for (event, value) in hooks {
                guard let all = value as? [Any] else { continue }   // not a list: not ours, left as it is
                let groups = all.filter { !Self.isOurs($0) }
                hooks[event] = groups.isEmpty ? nil : groups
            }
            s["hooks"] = hooks.isEmpty ? nil : hooks
            if ((s["statusLine"] as? [String: Any])?["command"] as? String ?? "").contains(Self.statusMarker) {
                s["statusLine"] = nil
            }
            try writeSettings(s)
        }
        try? FileManager.default.removeItem(at: hookDir)
        return .removed
    }

    // MARK: Is it connected?

    /// All seven hooks are in settings.json, with the state each should record.
    func hooksInSettings() -> Bool {
        guard let hooks = (try? readSettings())?["hooks"] as? [String: Any] else { return false }
        return Self.wanted.allSatisfy { w in
            (hooks[w.event] as? [Any] ?? []).contains { g in
                let cmds = ((g as? [String: Any])?["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String }
                return cmds.contains(Self.hookCommand(w.state))
            }
        }
    }

    /// The scripts in ~/.claude/claudebar are the ones this app carries.
    func scriptsCurrent() -> Bool {
        Self.hookScripts.allSatisfy { name in
            guard let mine = try? Data(contentsOf: bundledHooks.appendingPathComponent(name)) else { return false }
            return (try? Data(contentsOf: hookDir.appendingPathComponent(name))) == mine
        }
    }

    func isConnected() -> Bool { hooksInSettings() && scriptsCurrent() }

    /// After an update: the hooks are in place but the scripts are older ones, so put the new ones in.
    func refreshScriptsIfNeeded() {
        if hooksInSettings() && !scriptsCurrent() { try? installScripts() }
    }

    func installScripts() throws {
        let fm = FileManager.default
        for name in Self.hookScripts where !fm.fileExists(atPath: bundledHooks.appendingPathComponent(name).path) {
            throw Failure.missingScripts(bundledHooks.path + " (\(name))")
        }
        do {
            try fm.createDirectory(at: hookDir, withIntermediateDirectories: true)
            for name in Self.hookScripts {
                let dest = hookDir.appendingPathComponent(name)
                try? fm.removeItem(at: dest)
                try fm.copyItem(at: bundledHooks.appendingPathComponent(name), to: dest)
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path)
            }
        } catch {
            throw Failure.write("Couldn't copy the hook scripts to \(hookDir.path): \(error.localizedDescription)")
        }
    }

    // MARK: The Claude checks

    /// Claude Code is on this Mac, in any of the places `ClaudeWords` looks.
    func claudeInstalled() -> Bool {
        !ClaudeWords.candidates(home: home).isEmpty
    }

    enum Login: Equatable { case loggedIn, loggedOut, unreadable }

    /// Logged in with a Claude account, or Claude Code has been used here with an API key (a `primaryApiKey` entry,
    /// only checked to be there: its value is never read or kept), or it has left transcripts.
    func login() -> Login {
        if FileManager.default.fileExists(atPath: claudeJSON.path) {
            if let data = try? Data(contentsOf: claudeJSON),
               let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let uuid = (o["oauthAccount"] as? [String: Any])?["accountUuid"] as? String ?? ""
                if !uuid.isEmpty || o.keys.contains("primaryApiKey") { return .loggedIn }
            } else if !hasTranscripts() {
                return .unreadable
            }
        }
        return hasTranscripts() ? .loggedIn : .loggedOut
    }

    /// Any `.jsonl` in a project folder under ~/.claude/projects.
    func hasTranscripts() -> Bool {
        let fm = FileManager.default
        let projects = claudeDir.appendingPathComponent("projects")
        for dir in (try? fm.contentsOfDirectory(atPath: projects.path)) ?? [] {
            let names = (try? fm.contentsOfDirectory(atPath: projects.appendingPathComponent(dir).path)) ?? []
            if names.contains(where: { $0.hasSuffix(".jsonl") }) { return true }
        }
        return false
    }

    /// The `claude` command to run for logging in: the usual places first, then any copy found.
    func claudeExecutable() -> URL? {
        let fm = FileManager.default
        let usual = [home.appendingPathComponent(".local/bin/claude").path] + ClaudeWords.systemBins
        if let p = usual.first(where: { fm.isExecutableFile(atPath: $0) }) { return URL(fileURLWithPath: p) }
        return ClaudeWords.candidates(home: home).first { fm.isExecutableFile(atPath: $0.path) && $0.pathExtension != "js" }
    }

    /// The Terminal script behind "Log in": starts Claude Code, which asks to log in when nobody is.
    static func loginScript(claude: URL?) -> String {
        let quoted = claude.map { "'" + $0.path.replacingOccurrences(of: "'", with: #"'\''"#) + "'" } ?? "claude"
        return """
        #!/bin/zsh -l
        # Written by Claude Buddy: starts Claude Code so you can log in. If it doesn't ask, type /login.
        cd "$HOME"
        clear
        echo "Claude Buddy: starting Claude Code so you can log in (type /login if it doesn't ask)."
        echo
        if command -v claude >/dev/null 2>&1; then exec claude; else exec \(quoted); fi

        """
    }

    /// Writes the login script to the app's caches folder and opens it, so Terminal shows Claude Code's own login.
    /// Opening a `.command` file needs no Apple Events permission.
    func openLogin() -> Bool {
        let fm = FileManager.default
        let dir = (fm.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory)
            .appendingPathComponent("com.dianussuqlain.claudebuddy")
        let url = dir.appendingPathComponent("Log in to Claude.command")
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try Self.loginScript(claude: claudeExecutable()).write(to: url, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        } catch { return false }
        return NSWorkspace.shared.open(url)
    }

    static let getClaudeCodeURL = URL(string: "https://code.claude.com/docs/en/setup")!
}

// MARK: - Start at login

enum LoginItem {
    static let legacyAgent = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/com.dianussuqlain.claudebuddy.plist")

    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Shows in System Settings → General → Login Items as "Claude Buddy". Turning it on removes the old
    /// LaunchAgent from `install.sh --login`, so the app doesn't start twice (the file only: unloading it would
    /// stop this very app if that's what started it).
    /// Returns what went wrong, in plain words, or nil. When macOS wants the person to approve it first,
    /// says so and opens Login Items in System Settings.
    @discardableResult
    static func set(_ on: Bool) -> String? {
        let app = SMAppService.mainApp
        do {
            if on {
                if app.status != .enabled { try app.register() }
                try? FileManager.default.removeItem(at: legacyAgent)
                if app.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                    return "macOS asks you to allow it: turn Claude Buddy on in System Settings → General → Login Items."
                }
            } else if app.status == .enabled || app.status == .requiresApproval {
                try app.unregister()   // .notRegistered / .notFound: nothing to undo
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// Someone set it up with the old LaunchAgent: move them over to the login item.
    static func migrateLegacy() {
        if FileManager.default.fileExists(atPath: legacyAgent.path) { set(true) }
    }

    /// Started by macOS at login (not opened by hand): the login item's launch event says so, and the old
    /// LaunchAgent's process carries its job label (launchd sets XPC_SERVICE_NAME; apps opened by hand get
    /// "application.…"). Read at the start of `applicationDidFinishLaunching`, while the launch event is current.
    static func launchedAtLogin() -> Bool {
        if ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == "com.dianussuqlain.claudebuddy" { return true }
        guard let e = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return e.eventID == kAEOpenApplication
            && e.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

// MARK: - What to show when the app opens

enum LaunchAction: Equatable { case nothing, welcome, settings }

/// At launch: the welcome window until setup is complete (not at login: stay quiet until clicked), and Settings
/// when it was opened by hand. Opened again while running (Finder, Launchpad, Spotlight): welcome or Settings.
func launchAction(setupComplete: Bool, loginLaunch: Bool, reopen: Bool) -> LaunchAction {
    if reopen { return setupComplete ? .settings : .welcome }
    if loginLaunch { return .nothing }
    return setupComplete ? .settings : .welcome
}

// MARK: - Command-line modes (install.sh)

/// `ClaudeBuddy --connect | --disconnect | --start-at-login | --stop-at-login`: does the job, prints, and quits.
/// Returns nil when there's no such argument, so the app starts as usual.
func runCommandLineMode(_ args: [String]) -> Int32? {
    let setup = Setup.live
    func fail(_ e: Any) -> Int32 { FileHandle.standardError.write(Data("Claude Buddy: \(e)\n".utf8)); return 1 }
    if args.contains("--connect") {
        do {
            let r = try setup.connect()
            print("Claude Code hooks installed in \(setup.settingsURL.path) (backup: \(setup.backupURL.lastPathComponent)).")
            if r.statusLineTaken {
                print("You already have a statusLine, so plan usage % won't be shown in Claude Buddy.")
                print("See 'Already have a status line?' in the README to add it.")
            }
            return 0
        } catch { return fail(error) }
    }
    if args.contains("--disconnect") {
        do {
            switch try setup.disconnect() {
            case .removed: print("Claude Buddy's hooks were removed from \(setup.settingsURL.path).")
            case .keptForTouchbarClaude: print("The Claude Code hooks and \(setup.hookDir.path) were kept: Touchbar Claude still uses them.")
            }
            return 0
        } catch { return fail(error) }
    }
    if args.contains("--start-at-login") || args.contains("--stop-at-login") {
        let on = args.contains("--start-at-login")
        if let e = LoginItem.set(on) { return fail(e) }
        print(on ? "Claude Buddy will start at login (System Settings → General → Login Items)." : "Claude Buddy won't start at login.")
        return 0
    }
    return nil
}
