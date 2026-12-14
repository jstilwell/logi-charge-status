import Foundation
import IOKit.hid
import OSLog

let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "logi-charge-status", category: "battery")

/// One device paired to a receiver, as last read.
struct DeviceStatus: Equatable, Identifiable {
    /// The receiver's location and the slot: stable while the receiver stays in the same port.
    let id: String
    var name: String
    var kind: DeviceKind
    var battery: Battery
    var receiver: String
    var slot: UInt8
    var updated: Date
    /// False when the last read got no answer, as when the device is asleep or off; the rest is
    /// what it said before.
    var isResponding = true

    /// The device the menu bar shows: the one with the least charge, among those answering if any are.
    static func shown(in devices: [DeviceStatus]) -> DeviceStatus? {
        let candidates = devices.contains(where: \.isResponding) ? devices.filter(\.isResponding) : devices
        return candidates.min { $0.chargeRank < $1.chargeRank }
    }

    private var chargeRank: Int {
        if let percent = battery.percent { return percent }
        return switch battery.level {
        case .critical: 5
        case .low: 15
        case .good: 50
        case .full, nil: 100
        }
    }
}

/// Finds Logitech receivers as they come and go, and reads every paired device's battery.
@MainActor
final class BatteryMonitor {
    private(set) var devices: [DeviceStatus] = []
    /// Set when a receiver is plugged in but can't be opened.
    private(set) var openFailure: IOReturn?
    var onChange: (() -> Void)?
    /// Called each time a refresh has read every slot.
    var onRefreshed: (() -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var channels: [ReceiverChannel] = []
    private var isRefreshing = false
    private var refreshAgain = false

    func start() {
        // Logitech's HID++ interface: vendor-defined usage page 0xFF00, on Bolt, Unifying, and
        // Lightspeed receivers alike.
        let match: [String: Any] = [kIOHIDVendorIDKey: 0x046D, kIOHIDPrimaryUsagePageKey: 0xFF00]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.added(device) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.removed(device) }
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func added(_ device: IOHIDDevice) {
        do {
            channels.append(try ReceiverChannel(device: device))
            openFailure = nil
        } catch ReceiverChannel.Failure.notOpened(let result) {
            log.error("Couldn't open a receiver: \(UInt32(bitPattern: result), format: .hex)")
            openFailure = result
            onChange?()
            return
        } catch {
            return
        }
        refresh()
    }

    private func removed(_ device: IOHIDDevice) {
        guard let index = channels.firstIndex(where: { $0.device === device }) else { return }
        let channel = channels.remove(at: index)
        channel.close()
        devices.removeAll { $0.id.hasPrefix("\(channel.locationID)-") }
        onChange?()
    }

    /// Reads every slot of every receiver. A call while one is underway runs again after it.
    func refresh() {
        guard !isRefreshing else { refreshAgain = true; return }
        isRefreshing = true
        Task {
            repeat {
                refreshAgain = false
                for channel in channels {
                    for slot in HIDPP.slots { await read(slot: slot, of: channel) }
                }
            } while refreshAgain
            isRefreshing = false
            onRefreshed?()
        }
    }

    private func read(slot: UInt8, of channel: ReceiverChannel) async {
        let id = "\(channel.locationID)-\(slot)"
        do {
            guard let battery = try await battery(slot: slot, channel: channel) else { return }
            let (name, kind) = try await identity(slot: slot, channel: channel)
            let status = DeviceStatus(id: id, name: name, kind: kind, battery: battery, receiver: channel.name, slot: slot, updated: .now)
            if let index = devices.firstIndex(where: { $0.id == id }) { devices[index] = status } else { devices.append(status) }
        } catch {
            // An empty slot, or a device that's asleep or off: the receiver can't tell them apart,
            // so a device read before stays, marked as not answering.
            guard let index = devices.firstIndex(where: { $0.id == id }), devices[index].isResponding else { return }
            devices[index].isResponding = false
        }
        devices.sort { ($0.receiver, $0.slot) < ($1.receiver, $1.slot) }
        onChange?()
    }

    private func battery(slot: UInt8, channel: ReceiverChannel) async throws -> Battery? {
        if let index = try await featureIndex(.unifiedBattery, slot: slot, channel: channel) {
            return HIDPP.unifiedBattery(from: try await channel.send(HIDPP.request(slot: slot, featureIndex: index, function: 1)))
        }
        if let index = try await featureIndex(.batteryStatus, slot: slot, channel: channel) {
            return HIDPP.batteryStatus(from: try await channel.send(HIDPP.request(slot: slot, featureIndex: index, function: 0)))
        }
        return nil
    }

    private func identity(slot: UInt8, channel: ReceiverChannel) async throws -> (String, DeviceKind) {
        guard let index = try await featureIndex(.deviceName, slot: slot, channel: channel) else { return ("Device \(slot)", .other) }
        let length = Int(try await channel.send(HIDPP.request(slot: slot, featureIndex: index, function: 0)).first ?? 0)
        var name: [UInt8] = []
        while name.count < length {
            let chunk = HIDPP.nameChunk(from: try await channel.send(HIDPP.request(slot: slot, featureIndex: index, function: 1, params: [UInt8(name.count)])), remaining: length - name.count)
            if chunk.isEmpty { break }
            name += chunk
        }
        let kind = DeviceKind(code: try await channel.send(HIDPP.request(slot: slot, featureIndex: index, function: 2)).first ?? 0xFF)
        return (String(decoding: name, as: UTF8.self), kind)
    }

    private func featureIndex(_ feature: HIDPP.Feature, slot: UInt8, channel: ReceiverChannel) async throws -> UInt8? {
        HIDPP.featureIndex(from: try await channel.send(HIDPP.featureIndexRequest(slot: slot, feature: feature)))
    }
}
