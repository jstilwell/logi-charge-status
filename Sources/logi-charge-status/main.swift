import AppKit

/// Prints what `monitor` found and quits: the menu's contents, for a terminal.
@MainActor func printStatus(of monitor: BatteryMonitor) -> Never {
    if monitor.devices.isEmpty { print(monitor.nothingRead) }
    for device in monitor.devices { print("\(device.name) (\(device.connection)): \(device.battery.details)") }
    exit(monitor.devices.isEmpty ? 1 : 0)
}

if CommandLine.arguments.contains("--status") {
    let monitor = BatteryMonitor()
    monitor.onRefreshed = { printStatus(of: monitor) }
    monitor.start()
    // With no receiver or Bluetooth device connected, no refresh ever starts.
    Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { _ in MainActor.assumeIsolated { printStatus(of: monitor) } }
    RunLoop.main.run()
}

let delegate = AppDelegate()
let app = NSApplication.shared
app.delegate = delegate
// Menu bar only (no Dock icon), even when the binary runs outside its .app bundle.
app.setActivationPolicy(.accessory)
app.run()
