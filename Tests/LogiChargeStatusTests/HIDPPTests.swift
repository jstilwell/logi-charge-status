import Testing
@testable import logi_charge_status

/// Bytes captured from an MX Master 4 in slot 1 of a Logi Bolt receiver.
struct HIDPPTests {
    private func bytes(_ hex: String) -> [UInt8] { hex.split(separator: " ").map { UInt8($0, radix: 16)! } }

    @Test func buildsALongRequest() {
        let request = HIDPP.featureIndexRequest(slot: 1, feature: .unifiedBattery)
        #expect(request == bytes("11 01 00 0B 10 04 00 00 00 00 00 00 00 00 00 00 00 00 00 00"))
    }

    @Test func readsTheFeatureIndex() {
        let request = HIDPP.featureIndexRequest(slot: 1, feature: .unifiedBattery)
        let report = bytes("11 01 00 0B 09 00 05 00 00 00 00 00 00 00 00 00 00 00 00 00")
        guard case .answer(let params) = HIDPP.reply(to: request, in: report) else { Issue.record("no answer"); return }
        #expect(HIDPP.featureIndex(from: params) == 9)
        #expect(HIDPP.featureIndex(from: [0, 0, 0]) == nil)
    }

    @Test func readsAnEmptySlotAsAnError() {
        let request = HIDPP.featureIndexRequest(slot: 2, feature: .unifiedBattery)
        // The receiver answers with a short report.
        let report = bytes("10 02 8F 00 0B 09 00")
        #expect(HIDPP.reply(to: request, in: report) == .error(9))
    }

    @Test func readsADeviceError() {
        let request = HIDPP.request(slot: 1, featureIndex: 9, function: 1)
        let report = bytes("11 01 FF 09 1B 05 00 00 00 00 00 00 00 00 00 00 00 00 00 00")
        #expect(HIDPP.reply(to: request, in: report) == .error(5))
    }

    @Test func ignoresOtherReports() {
        let request = HIDPP.request(slot: 1, featureIndex: 9, function: 1)
        // Another slot, another app's software ID, and a notification.
        #expect(HIDPP.reply(to: request, in: bytes("11 02 09 1B 64 08 03 01 00 00 00 00 00 00 00 00 00 00 00 00")) == nil)
        #expect(HIDPP.reply(to: request, in: bytes("11 01 09 11 64 08 03 01 00 00 00 00 00 00 00 00 00 00 00 00")) == nil)
        #expect(HIDPP.reply(to: request, in: bytes("11 01 09 00 64 08 03 01 00 00 00 00 00 00 00 00 00 00 00 00")) == nil)
        #expect(HIDPP.reply(to: request, in: bytes("10 01 8F 00 0B 09 00")) == nil)
    }

    @Test func readsUnifiedBattery() {
        let request = HIDPP.request(slot: 1, featureIndex: 9, function: 1)
        let report = bytes("11 01 09 1B 64 08 03 01 00 00 00 00 00 00 00 00 00 00 00 00")
        guard case .answer(let params) = HIDPP.reply(to: request, in: report) else { Issue.record("no answer"); return }
        let battery = HIDPP.unifiedBattery(from: params)
        #expect(battery == Battery(percent: 100, level: .full, charging: .charged, power: .wired))
        #expect(battery?.summary == "100%")
        #expect(battery?.isLow == false)
    }

    @Test func readsALevelWithoutAPercentage() {
        let battery = HIDPP.unifiedBattery(from: [0, 0x02, 0, 0])
        #expect(battery == Battery(percent: nil, level: .low, charging: .discharging, power: .unplugged))
        #expect(battery?.summary == "Low")
        #expect(battery?.isLow == true)
        // The level isn't said twice when it is the summary.
        #expect(battery?.details == "Low · On battery · Unplugged")
        #expect(Battery(percent: 86, level: .good, charging: .discharging, power: nil).details == "86% · Good · On battery")
    }

    @Test func readsOlderBatteryStatus() {
        #expect(HIDPP.batteryStatus(from: [50, 20, 1]) == Battery(percent: 50, level: nil, charging: .charging, power: nil))
        #expect(HIDPP.batteryStatus(from: [8, 5, 0])?.isLow == true)
    }

    @Test func cutsTheNameToItsLength() {
        #expect(HIDPP.nameChunk(from: Array("MX Master 4".utf8) + [0, 0, 0, 0, 0], remaining: 11) == Array("MX Master 4".utf8))
    }

    @Test func readsABluetoothDeviceAtTheDirectIndex() {
        let request = HIDPP.featureIndexRequest(slot: HIDPP.directIndex, feature: .unifiedBattery)
        #expect(request[1] == 0xFF)
        let report = bytes("11 FF 00 0B 08 00 05 00 00 00 00 00 00 00 00 00 00 00 00 00")
        guard case .answer(let params) = HIDPP.reply(to: request, in: report) else { Issue.record("no answer"); return }
        #expect(HIDPP.featureIndex(from: params) == 8)
    }

    @Test func tellsBluetoothFromAReceiver() {
        #expect(ReceiverChannel.isBluetooth(transport: "Bluetooth Low Energy"))
        #expect(ReceiverChannel.isBluetooth(transport: "Bluetooth"))
        #expect(!ReceiverChannel.isBluetooth(transport: "USB"))
        #expect(!ReceiverChannel.isBluetooth(transport: nil))
    }
}
