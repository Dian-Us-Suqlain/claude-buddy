import Cocoa

// MARK: - Settings window

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var controls: [(NSControl, () -> Void)] = []   // each control and how to refresh it from Settings
    private var boxes: [ActionBox] = []                     // targets for the controls (a control doesn't retain its target)

    private func bind(_ c: NSControl, _ action: @escaping () -> Void) {
        let box = ActionBox(action)
        boxes.append(box)
        c.target = box
        c.action = #selector(ActionBox.fire)
    }
    var onResetPosition: (() -> Void)?

    func show() {
        if window == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 100), styleMask: [.titled, .closable],
                         backing: .buffered, defer: false)
        w.title = "Claude Buddy Settings"
        w.isReleasedWhenClosed = false
        w.delegate = self

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)

        func heading(_ s: String) -> NSTextField {
            let l = NSTextField(labelWithString: s)
            l.font = .systemFont(ofSize: 13, weight: .semibold)
            return l
        }
        func check(_ title: String, indent: CGFloat = 0, get: @escaping () -> Bool, set: @escaping (Bool) -> Void,
                   enabled: @escaping () -> Bool = { true }) -> NSView {
            let b = NSButton(checkboxWithTitle: title, target: nil, action: nil)
            bind(b) { set(b.state == .on) }
            controls.append((b, { b.state = get() ? .on : .off; b.isEnabled = enabled() }))
            return indented(b, indent)
        }
        func note(_ s: String, indent: CGFloat) -> NSView {
            let l = NSTextField(wrappingLabelWithString: s)
            l.font = .systemFont(ofSize: 11)
            l.textColor = .secondaryLabelColor
            l.preferredMaxLayoutWidth = 360 - indent
            return indented(l, indent)
        }
        func indented(_ v: NSView, _ by: CGFloat) -> NSView {
            guard by > 0 else { return v }
            let row = NSStackView(views: [v])
            row.edgeInsets = NSEdgeInsets(top: 0, left: by, bottom: 0, right: 0)
            return row
        }

        // Where the mascot shows
        stack.addArrangedSubview(heading("Show the mascot"))
        stack.addArrangedSubview(check("On the desktop (floating)", get: { Settings.desktopMode }, set: { Settings.desktopMode = $0 }))

        let size = NSPopUpButton(frame: .zero, pullsDown: false)
        size.addItems(withTitles: Settings.Size.allCases.map(\.title))
        bind(size) { Settings.desktopSize = Settings.Size.allCases[max(0, size.indexOfSelectedItem)] }
        controls.append((size, {
            size.selectItem(at: Settings.Size.allCases.firstIndex(of: Settings.desktopSize) ?? 1)
            size.isEnabled = Settings.desktopMode
        }))
        let reset = NSButton(title: "Reset position", target: nil, action: nil)
        bind(reset) { [weak self] in self?.onResetPosition?() }
        reset.bezelStyle = .rounded
        controls.append((reset, { reset.isEnabled = Settings.desktopMode }))
        let sizeRow = NSStackView(views: [NSTextField(labelWithString: "Size:"), size, reset])
        sizeRow.spacing = 8
        stack.addArrangedSubview(indented(sizeRow, 20))

        let desktopOn = { Settings.desktopMode }
        stack.addArrangedSubview(check("Show status text", indent: 20, get: { Settings.showStateLabel }, set: { Settings.showStateLabel = $0 }, enabled: desktopOn))
        stack.addArrangedSubview(check("Float over full-screen apps", indent: 20, get: { Settings.overFullScreen }, set: { Settings.overFullScreen = $0 }, enabled: desktopOn))

        stack.addArrangedSubview(check("In the menu bar (animated)", get: { Settings.menuBarMascot }, set: { Settings.menuBarMascot = $0 }))
        stack.addArrangedSubview(check("On the Touch Bar", get: { Settings.touchBarMode }, set: { Settings.touchBarMode = $0 },
                                       enabled: { Settings.hasTouchBar }))
        if !Settings.hasTouchBar {
            stack.addArrangedSubview(note("This Mac has no Touch Bar.", indent: 20))
        }
        stack.addArrangedSubview(note("The menu bar icon always stays, so Claude Buddy can be reached even with everything else off.", indent: 0))

        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(heading("Behaviour"))
        stack.addArrangedSubview(check("Only while Claude is running", get: { Settings.onlyWithClaude }, set: { Settings.onlyWithClaude = $0 }))
        stack.addArrangedSubview(check("Run slash commands right away (press Return for you)", get: { Settings.runCommands }, set: { Settings.runCommands = $0 }))
        if Settings.hasTouchBar {
            stack.addArrangedSubview(check("Touch Bar: pop up when the status changes", get: { Settings.autoShow }, set: { Settings.autoShow = $0 },
                                           enabled: { Settings.touchBarMode }))
            stack.addArrangedSubview(check("Touch Bar: keep it showing", get: { Settings.keepShowing }, set: { Settings.keepShowing = $0 },
                                           enabled: { Settings.touchBarMode }))
        }

        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            content.widthAnchor.constraint(equalToConstant: 420),
        ])
        w.contentView = content
        window = w
        NotificationCenter.default.addObserver(forName: Settings.changed, object: nil, queue: .main) { [weak self] _ in self?.refresh() }
    }

    private func refresh() { controls.forEach { $0.1() } }
}

/// Lets a closure be a control's target.
final class ActionBox: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func fire() { action() }
}
