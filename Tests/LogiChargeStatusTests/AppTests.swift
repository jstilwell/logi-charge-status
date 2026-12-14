import Foundation
import Testing
@testable import logi_charge_status

struct AppTests {
    private func device(_ slot: UInt8, percent: Int?, level: Battery.Level? = nil, responding: Bool = true) -> DeviceStatus {
        DeviceStatus(id: "1-\(slot)", name: "Device \(slot)", kind: .mouse,
                     battery: Battery(percent: percent, level: level, charging: .discharging, power: nil),
                     connection: "USB Receiver, slot \(slot)", slot: slot, updated: .now, isResponding: responding)
    }

    @Test func showsTheDeviceWithTheLeastCharge() {
        #expect(DeviceStatus.shown(in: [device(1, percent: 80), device(2, percent: 30)])?.slot == 2)
        // A level without a percentage ranks by what it means.
        #expect(DeviceStatus.shown(in: [device(1, percent: 40), device(2, percent: nil, level: .critical)])?.slot == 2)
        #expect(DeviceStatus.shown(in: []) == nil)
    }

    @Test func prefersDevicesThatAnswer() {
        #expect(DeviceStatus.shown(in: [device(1, percent: 80), device(2, percent: 5, responding: false)])?.slot == 1)
        #expect(DeviceStatus.shown(in: [device(1, percent: 80, responding: false)])?.slot == 1)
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
