import AppKit
import Testing
@testable import logi_charge_status

struct AppTests {
    private func device(_ slot: UInt8, percent: Int?, level: Battery.Level? = nil, charging: Battery.Charging = .discharging, responding: Bool = true) -> DeviceStatus {
        DeviceStatus(id: "1-\(slot)", name: "Device \(slot)", kind: .mouse,
                     battery: Battery(percent: percent, level: level, charging: charging, power: nil),
                     connection: "USB Receiver, slot \(slot)", slot: slot, updated: .now, isResponding: responding)
    }

    @Test func showsTheDeviceWithTheLeastCharge() {
        #expect(DeviceStatus.shown(in: [device(1, percent: 80), device(2, percent: 30)])?.slot == 2)
        // A level without a percentage ranks by what it means.
        #expect(DeviceStatus.shown(in: [device(1, percent: 40), device(2, percent: nil, level: .critical)])?.slot == 2)
        #expect(DeviceStatus.shown(in: []) == nil)
    }

    @Test func showsADeviceThatNeedsChargingFirst() {
        // A lower one that's charging doesn't hide one that needs a charge.
        #expect(DeviceStatus.shown(in: [device(1, percent: 5, charging: .charging), device(2, percent: 8)])?.slot == 2)
        // Nor does one above the low mark hide a device that reports only Low.
        #expect(DeviceStatus.shown(in: [device(1, percent: 12), device(2, percent: nil, level: .low)])?.slot == 2)
    }

    @Test func prefersDevicesThatAnswer() {
        #expect(DeviceStatus.shown(in: [device(1, percent: 80), device(2, percent: 5, responding: false)])?.slot == 1)
        #expect(DeviceStatus.shown(in: [device(1, percent: 80, responding: false)])?.slot == 1)
    }

    @MainActor @Test func aboutWindowClosesFromTheKeyboard() throws {
        _ = NSApplication.shared
        let panel = AboutPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.orderFront(nil)
        let commandW = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
                                                     context: nil, characters: "w", charactersIgnoringModifiers: "w", isARepeat: false, keyCode: 13))
        #expect(panel.performKeyEquivalent(with: commandW))
        #expect(!panel.isVisible)
        panel.orderFront(nil)
        panel.cancelOperation(nil)
        #expect(!panel.isVisible)
    }

    @Test func updatesNeedAFeedAndAKey() {
        let feed = "https://github.com/jstilwell/logi-charge-status/releases/latest/download/appcast.xml"
        #expect(Updates.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "abc"]))
        #expect(!Updates.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": ""]))
        #expect(!Updates.isConfigured(["SUFeedURL": "http://example.com/appcast.xml", "SUPublicEDKey": "abc"]))
    }

    @Test func aboutLinksToTheWebsiteAndEmail() {
        #expect(AboutView.website.absoluteString == "https://logi-charge-status.jesse.id")
        #expect(AboutView.email == "contact@jesse.id")
    }
}
