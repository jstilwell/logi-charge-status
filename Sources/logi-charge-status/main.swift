import AppKit

/// Prints what `monitor` found and quits: the menu's contents, for a terminal.
@MainActor func printStatus(of monitor: BatteryMonitor) -> Never {
    if monitor.devices.isEmpty { print("No Logitech receiver or device found") }
    for device in monitor.devices {
        let battery = device.battery
        let details = [battery.level?.rawValue, battery.charging.rawValue, battery.power?.rawValue].compactMap { $0 }
        print("\(device.name) (\(device.connection)): \(battery.summary) · \(details.joined(separator: " · "))")
    }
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
