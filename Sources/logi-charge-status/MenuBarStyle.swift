import Foundation

/// What the menu bar shows, as chosen in the menu's Menu Bar submenu, saved in user defaults.
struct MenuBarStyle: Equatable {
    var showsIcons = true
    var showsPercentages = true
    /// One menu bar item per device, rather than one for the device with the least charge.
    var showsEveryDevice = false

    private enum Key {
        static let showsIcons = "showsIcons", showsPercentages = "showsPercentages", showsEveryDevice = "showsEveryDevice"
    }

    init() {}

    init(defaults: UserDefaults) {
        let defaultStyle = MenuBarStyle()
        showsIcons = defaults.object(forKey: Key.showsIcons) as? Bool ?? defaultStyle.showsIcons
        showsPercentages = defaults.object(forKey: Key.showsPercentages) as? Bool ?? defaultStyle.showsPercentages
        showsEveryDevice = defaults.object(forKey: Key.showsEveryDevice) as? Bool ?? defaultStyle.showsEveryDevice
        // A hand-edited pair of offs would leave nothing to click.
        if !showsIcons && !showsPercentages { showsIcons = true }
    }

    func save(to defaults: UserDefaults) {
        defaults.set(showsIcons, forKey: Key.showsIcons)
        defaults.set(showsPercentages, forKey: Key.showsPercentages)
        defaults.set(showsEveryDevice, forKey: Key.showsEveryDevice)
    }

    /// The devices to show, one menu bar item each, left to right. Nil stands for the one item shown
    /// when no device is found, so the menu stays reachable.
    func shownDevices(_ devices: [DeviceStatus]) -> [DeviceStatus?] {
        if devices.isEmpty { return [nil] }
        return showsEveryDevice ? devices : [DeviceStatus.shown(in: devices)]
    }

    /// What an item shows. The icon stays when there's no text, so an item is never empty. A device that
    /// needs charging shows its charge even with percentages off, so low reads as more than an icon's color.
    func content(for device: DeviceStatus?) -> (text: String, showsIcon: Bool) {
        let text = showsPercentages || device?.battery.needsCharge == true ? device?.battery.summary ?? "" : ""
        return (text, showsIcons || text.isEmpty)
    }

    /// What VoiceOver says for an item, whatever it shows.
    static func accessibilityLabel(for device: DeviceStatus?) -> String {
        guard let device else { return "logi-charge-status: no Logitech device found" }
        let battery = device.battery
        let parts: [String?] = [
            "\(device.name), battery \(battery.summary)",
            battery.isCharging ? "charging" : battery.isPowered ? "on power" : nil,
            battery.needsCharge ? "low" : nil,
            device.isResponding ? nil : "not responding",
        ]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}
