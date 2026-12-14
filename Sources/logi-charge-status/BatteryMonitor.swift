import Foundation
import IOKit.hid
import OSLog

let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "logi-charge-status", category: "battery")

/// One device paired to a receiver, as last read.
struct DeviceStatus: Equatable, Identifiable {
    /// The receiver's or Bluetooth device's location, and the slot: stable while it stays connected
    /// the same way.
    let id: String
    var name: String
    var kind: DeviceKind
    var battery: Battery
    /// How it's connected: "USB Receiver, slot 1", or "Bluetooth".
    var connection: String
    var slot: UInt8
    var updated: Date
    /// False when the last read got no answer, as when the device is asleep or off; the rest is
    /// what it said before.
    var isResponding = true

    /// The device the menu bar shows: one that needs charging, else the one with the least charge, among
    /// those answering if any are.
    static func shown(in devices: [DeviceStatus]) -> DeviceStatus? {
        let candidates = devices.contains(where: \.isResponding) ? devices.filter(\.isResponding) : devices
        return candidates.min { ($0.battery.needsCharge ? 0 : 1, $0.chargeRank) < ($1.battery.needsCharge ? 0 : 1, $1.chargeRank) }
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
    /// Set when a receiver or device is connected but can't be opened.
    private(set) var openFailure: IOReturn?
    /// Ones macOS wouldn't let us open, as without Input Monitoring access: tried again on each refresh.
    private var unopened: [IOHIDDevice] = []
    /// Why `devices` is empty, for the menu and `--status`.
    var nothingRead: String { openFailure == nil ? "No Logitech receiver or device found" : "Couldn't open a Logitech device" }
    var onChange: (() -> Void)?
    /// Called each time a refresh has read every slot.
    var onRefreshed: (() -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private var channels: [ReceiverChannel] = []
    private var isRefreshing = false
    private var refreshAgain = false

    func start() {
        // Logitech's HID++ interface: vendor-defined usage page 0xFF00 on Bolt, Unifying, and
        // Lightspeed receivers, and 0xFF43 among the collections of a device on Bluetooth.
        let matches: [[String: Any]] = [
            [kIOHIDVendorIDKey: 0x046D, kIOHIDPrimaryUsagePageKey: 0xFF00],
            [kIOHIDVendorIDKey: 0x046D, kIOHIDDeviceUsagePageKey: 0xFF43],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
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
        guard open(device) else { return }
        refresh()
    }

    /// Whether `device` opened. One macOS refuses is kept to try again, and asks for access.
    private func open(_ device: IOHIDDevice) -> Bool {
        guard !channels.contains(where: { $0.device === device }) else { return true }
        do {
            channels.append(try ReceiverChannel(device: device))
            unopened.removeAll { $0 === device }
            openFailure = unopened.isEmpty ? nil : openFailure
            return true
        } catch ReceiverChannel.Failure.notOpened(let result) {
            log.error("Couldn't open a Logitech device: \(UInt32(bitPattern: result), format: .hex)")
            openFailure = result
            if !unopened.contains(where: { $0 === device }) { unopened.append(device) }
            // A Bluetooth mouse or keyboard needs Input Monitoring; this asks once, and lists the app
            // in System Settings.
            if result == kIOReturnNotPermitted { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
            onChange?()
            return false
        } catch {
            return false
        }
    }

    private func removed(_ device: IOHIDDevice) {
        unopened.removeAll { $0 === device }
        if unopened.isEmpty, openFailure != nil {
            openFailure = nil
            onChange?()
        }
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
        // Access may have been granted since.
        for device in unopened { _ = open(device) }
        Task {
            repeat {
                refreshAgain = false
                for channel in channels {
                    for slot in channel.slots { await read(slot: slot, of: channel) }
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
            let connection = channel.isBluetooth ? "Bluetooth" : "\(channel.name), slot \(slot)"
            let status = DeviceStatus(id: id, name: name, kind: kind, battery: battery, connection: connection, slot: slot, updated: .now)
            if let index = devices.firstIndex(where: { $0.id == id }) {
                var before = devices[index]
                before.updated = status.updated
                devices[index] = status
                // Only the read time moved: redrawing would rebuild an open menu under the cursor.
                if before == status { return }
            } else {
                devices.append(status)
            }
        } catch {
            // An empty slot, or a device that's asleep or off: the receiver can't tell them apart,
            // so a device read before stays, marked as not answering.
            guard let index = devices.firstIndex(where: { $0.id == id }), devices[index].isResponding else { return }
            devices[index].isResponding = false
        }
        devices.sort { ($0.connection, $0.slot) < ($1.connection, $1.slot) }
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
