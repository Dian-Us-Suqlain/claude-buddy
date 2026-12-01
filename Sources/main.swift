import Cocoa

// App start-up. Everything else lives in the other files, so the checks in tests/ can build them without this.
// `--connect`, `--disconnect`, `--start-at-login` and `--stop-at-login` (used by install.sh) do their job and quit.
if let code = runCommandLineMode(CommandLine.arguments) { exit(code) }

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
