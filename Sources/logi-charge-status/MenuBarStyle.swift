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

    /// What an item shows. The icon stays when there's no text, so an item is never empty.
    func content(for device: DeviceStatus?) -> (text: String, showsIcon: Bool) {
        let text = showsPercentages ? device?.battery.summary ?? "" : ""
        return (text, showsIcons || text.isEmpty)
    }
}
