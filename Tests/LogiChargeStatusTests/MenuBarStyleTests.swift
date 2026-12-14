import Foundation
import Testing
@testable import logi_charge_status

struct MenuBarStyleTests {
    private func device(_ slot: UInt8, percent: Int, charging: Battery.Charging = .discharging, power: Battery.Power? = nil) -> DeviceStatus {
        DeviceStatus(id: "1-\(slot)", name: "Device \(slot)", kind: slot == 1 ? .mouse : .keyboard,
                     battery: Battery(percent: percent, level: nil, charging: charging, power: power),
                     connection: "USB Receiver, slot \(slot)", slot: slot, updated: .now)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "MenuBarStyleTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func showsTheLowestOrEveryDevice() {
        let devices = [device(1, percent: 80), device(2, percent: 40)]
        var style = MenuBarStyle()
        #expect(style.shownDevices(devices).map { $0?.slot } == [2])
        style.showsEveryDevice = true
        #expect(style.shownDevices(devices).map { $0?.slot } == [1, 2])
        // With nothing found, one item still shows, to reach the menu.
        #expect(style.shownDevices([]).count == 1)
    }

    @Test func neverLeavesAnItemEmpty() {
        var style = MenuBarStyle()
        style.showsIcons = false
        #expect(style.content(for: device(1, percent: 80)) == ("80%", false))
        // No device, so no percentage: the icon comes back.
        #expect(style.content(for: nil) == ("", true))
        style.showsIcons = true
        style.showsPercentages = false
        #expect(style.content(for: device(1, percent: 80)) == ("", true))
        // Low shows its number anyway, but not while it charges.
        #expect(style.content(for: device(1, percent: 8)) == ("8%", true))
        #expect(style.content(for: device(1, percent: 8, charging: .charging)) == ("", true))
    }

    @Test func describesAnItemForVoiceOver() {
        #expect(MenuBarStyle.accessibilityLabel(for: device(1, percent: 80)) == "Device 1, battery 80%")
        #expect(MenuBarStyle.accessibilityLabel(for: device(1, percent: 8)) == "Device 1, battery 8%, low")
        #expect(MenuBarStyle.accessibilityLabel(for: device(1, percent: 8, charging: .charging)) == "Device 1, battery 8%, charging")
        var asleep = device(1, percent: 50, power: .wired)
        asleep.isResponding = false
        #expect(MenuBarStyle.accessibilityLabel(for: asleep) == "Device 1, battery 50%, on power, not responding")
        #expect(MenuBarStyle.accessibilityLabel(for: nil) == "logi-charge-status: no Logitech device found")
    }

    @Test func savesAndLoads() {
        let defaults = freshDefaults()
        #expect(MenuBarStyle(defaults: defaults) == MenuBarStyle())
        var style = MenuBarStyle()
        style.showsPercentages = false
        style.showsEveryDevice = true
        style.save(to: defaults)
        #expect(MenuBarStyle(defaults: defaults) == style)
        // Both off, as only a hand edit could leave them, brings the icons back.
        defaults.set(false, forKey: "showsIcons")
        #expect(MenuBarStyle(defaults: defaults).showsIcons)
    }

    @Test func knowsWhenADeviceIsOnPower() {
        #expect(device(1, percent: 50, charging: .charging).battery.isPowered)
        // Full and still on the cable.
        #expect(device(1, percent: 100, charging: .charged, power: .wired).battery.isPowered)
        #expect(!device(1, percent: 100, charging: .discharging, power: .unplugged).battery.isPowered)
    }
}
