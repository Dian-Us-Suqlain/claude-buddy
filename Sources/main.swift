import Cocoa

// App start-up. Everything else lives in the other files, so the checks in tests/ can build them without this.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
