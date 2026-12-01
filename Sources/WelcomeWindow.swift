import Cocoa

// MARK: - Welcome window (first run)

/// Shown until setup is complete: Claude Code installed, logged in, connected, and start at login.
/// Each row shows a tick or the button that fixes it, and re-checks every 2 s while the window is open,
/// so a login done in Terminal ticks by itself.
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var timer: Timer?
    private var boxes: [ActionBox] = []
    private var rows: [() -> Void] = []
    private var done: NSButton!
    private let loginBox = NSButton(checkboxWithTitle: "Start Claude Buddy when you log in", target: nil, action: nil)
    /// "Continue anyway": logged in some way the check can't see (API key in the environment, Bedrock, Vertex),
    /// or ~/.claude.json couldn't be read.
    private var loginOverride = false
    private var connectNote = ""

    var setup = Setup.live
    var onDone: (() -> Void)?
    var onVisibilityChange: (() -> Void)?
    var isOpen: Bool { window?.isVisible == true }

    func show() {
        if window == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        timer?.invalidate()
        timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer!, forMode: .common)
        onVisibilityChange?()
    }

    func close() { window?.close() }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        DispatchQueue.main.async { [weak self] in self?.onVisibilityChange?() }
    }

    private func bind(_ c: NSControl, _ action: @escaping () -> Void) {
        let box = ActionBox(action)
        boxes.append(box)
        c.target = box
        c.action = #selector(ActionBox.fire)
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 100), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "Welcome to Claude Buddy"
        w.isReleasedWhenClosed = false
        w.delegate = self

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 22, left: 26, bottom: 20, right: 26)

        let title = NSTextField(labelWithString: "Welcome to Claude Buddy")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(Self.wrapping("A little Claude mascot for your Mac that shows what Claude Code is doing: "
            + "on the desktop, in the menu bar or on the Touch Bar.", size: 13, color: .labelColor))
        stack.addArrangedSubview(Self.wrapping("Not made by or affiliated with Anthropic.", size: 11, color: .secondaryLabelColor))
        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)

        stack.addArrangedSubview(row(
            ok: { [unowned self] in self.installed },
            done: "Claude Code is installed", todo: "Claude Code isn't installed yet",
            button: "Get Claude Code", action: { NSWorkspace.shared.open(Setup.getClaudeCodeURL) }))

        stack.addArrangedSubview(loginRow())

        stack.addArrangedSubview(row(
            ok: { [unowned self] in self.connected },
            done: "Connected to Claude Code", todo: "Connect to Claude Code",
            button: "Connect", action: { [unowned self] in self.connect() },
            note: { [unowned self] connected in
                connected ? self.connectNote
                    : "Adds Claude Buddy's hooks and status line to ~/.claude/settings.json. Your other settings stay, "
                    + "and a backup is kept next to it."
            }))

        loginBox.state = .on
        stack.addArrangedSubview(loginBox)
        stack.setCustomSpacing(20, after: loginBox)

        done = NSButton(title: "Done", target: nil, action: nil)
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        bind(done) { [unowned self] in self.finish() }
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let bottom = NSStackView(views: [spacer, done])
        bottom.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(bottom)
        bottom.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -52).isActive = true

        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 460),
        ])
        w.contentView = content
        window = w
    }

    private static func wrapping(_ s: String, size: CGFloat, color: NSColor) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s)
        l.font = .systemFont(ofSize: size)
        l.textColor = color
        l.preferredMaxLayoutWidth = 400
        return l
    }

    private static func mark(_ ok: Bool) -> NSImage? {
        let img = NSImage(systemSymbolName: ok ? "checkmark.circle.fill" : "circle", accessibilityDescription: ok ? "done" : "to do")
        return img?.withSymbolConfiguration(.init(paletteColors: [ok ? .systemGreen : .tertiaryLabelColor]))
    }

    /// A row: a tick or an empty circle, a line of text, the button that fixes it, and an optional note under it.
    private func row(ok: @escaping () -> Bool, done: String, todo: String, button: String, action: @escaping () -> Void,
                     note: ((Bool) -> String)? = nil) -> NSView {
        let icon = NSImageView()
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let label = NSTextField(labelWithString: todo)
        let b = NSButton(title: button, target: nil, action: nil)
        b.bezelStyle = .rounded
        b.controlSize = .small
        bind(b, action)
        let line = NSStackView(views: [icon, label, b])
        line.spacing = 8
        let noteField = Self.wrapping("", size: 11, color: .secondaryLabelColor)
        noteField.preferredMaxLayoutWidth = 374
        let noteRow = NSStackView(views: [noteField])
        noteRow.edgeInsets = NSEdgeInsets(top: 0, left: 26, bottom: 0, right: 0)
        let v = NSStackView(views: [line, noteRow])
        v.orientation = .vertical
        v.alignment = .leading
        v.spacing = 2
        rows.append {
            let yes = ok()
            icon.image = Self.mark(yes)
            label.stringValue = yes ? done : todo
            b.isHidden = yes
            let n = note?(yes) ?? ""
            noteField.stringValue = n
            noteRow.isHidden = n.isEmpty
        }
        return v
    }

    private func loginRow() -> NSView {
        let icon = NSImageView()
        icon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        let label = NSTextField(labelWithString: "")
        let logIn = NSButton(title: "Log in", target: nil, action: nil)
        let anyway = NSButton(title: "Continue anyway", target: nil, action: nil)
        for b in [logIn, anyway] { b.bezelStyle = .rounded; b.controlSize = .small }
        bind(logIn) { [unowned self] in
            if !self.setup.openLogin() { self.alert("Couldn't open Terminal to log in. Run `claude` in Terminal and log in there.") }
        }
        bind(anyway) { [unowned self] in self.loginOverride = true; self.refresh() }
        let line = NSStackView(views: [icon, label, logIn, anyway])
        line.spacing = 8
        rows.append { [unowned self] in
            let state = self.login
            let yes = state == .loggedIn || self.loginOverride
            icon.image = Self.mark(yes)
            label.stringValue = yes ? "Logged in to Claude"
                : state == .unreadable ? "Couldn't read ~/.claude.json to check" : "Log in to Claude"
            logIn.isHidden = yes
            anyway.isHidden = yes   // an API key in the environment, Bedrock or Vertex can't be seen from here
        }
        return line
    }

    /// Setup steps 1–3 are ticked.
    var ready: Bool {
        installed && (login == .loggedIn || loginOverride) && connected
    }

    /// Checked once per refresh (every 2 s), and shared by the rows and Done.
    private var installed = false, login = Setup.Login.loggedOut, connected = false

    private func refresh() {
        installed = setup.claudeInstalled()
        login = setup.login()
        connected = setup.isConnected()
        rows.forEach { $0() }
        done.isEnabled = ready
    }

    private func connect() {
        do {
            let r = try setup.connect()
            connectNote = r.statusLineTaken
                ? "You already have a status line, so plan usage won't show in Claude Buddy. The README says how to add it."
                : ""
        } catch {
            alert("\(error)")
        }
        refresh()
    }

    private func finish() {
        refresh()
        guard ready else { return }
        if let e = LoginItem.set(loginBox.state == .on) {
            alert("Couldn't change start at login: \(e). You can turn it on later in Settings.")
        }
        Settings.setupDone = true
        window?.close()
        onDone?()
    }

    private func alert(_ text: String) {
        let a = NSAlert()
        a.messageText = "Claude Buddy"
        a.informativeText = text
        if let window { a.beginSheetModal(for: window) } else { a.runModal() }
    }
}
