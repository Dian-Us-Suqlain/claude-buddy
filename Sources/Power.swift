import Foundation
import IOKit.ps

/// Whether the Mac is running on battery, and a call when that changes (charger plugged in or out).
enum Power {
    static var onBattery: Bool {
        // `-powerSource ac|battery` (a launch argument, used only by tests/cpu.sh) pretends, for measuring.
        if let pretend = UserDefaults.standard.string(forKey: "powerSource") { return pretend == "battery" }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPSBatteryPowerValue
    }

    private static var onChange: (() -> Void)?

    /// Calls `change` on the main thread whenever the power source changes. Call once.
    static func watch(_ change: @escaping () -> Void) {
        onChange = change
        guard let source = IOPSNotificationCreateRunLoopSource({ _ in Power.onChange?() }, nil)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }
}
