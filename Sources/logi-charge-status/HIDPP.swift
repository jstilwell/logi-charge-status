import Foundation

/// Logitech's HID++ 2.0 protocol: building requests and reading replies. No I/O here, so all of it
/// is testable with bytes captured from real devices.
///
/// A long report is 20 bytes: report ID 0x11, the device's slot on the receiver, a feature index,
/// the function number (high nibble) with our software ID (low nibble), then up to 16 parameter bytes.
enum HIDPP {
    static let shortReportID: UInt8 = 0x10
    static let longReportID: UInt8 = 0x11
    static let longLength = 20
    /// Marks replies to our requests apart from other apps' (Logi Options+ uses its own) and from
    /// notifications, which carry 0.
    static let softwareID: UInt8 = 0x0B
    /// Receivers pair up to six devices, in slots 1 through 6.
    static let receiverSlots = Array<UInt8>(1...6)
    /// A device connected straight to the Mac, over Bluetooth, answers at this index instead.
    static let directIndex: UInt8 = 0xFF

    /// Feature IDs, which each device maps to its own indexes (the root feature, always at index 0,
    /// says which).
    enum Feature: UInt16 {
        case root = 0x0000
        case deviceName = 0x0005
        case batteryStatus = 0x1000
        case unifiedBattery = 0x1004
    }

    static func request(slot: UInt8, featureIndex: UInt8, function: UInt8, params: [UInt8] = []) -> [UInt8] {
        precondition(params.count <= longLength - 4 && function < 16)
        let head = [longReportID, slot, featureIndex, function << 4 | softwareID]
        return head + params + Array(repeating: 0, count: longLength - head.count - params.count)
    }

    /// Asks the root feature for the index of `feature`.
    static func featureIndexRequest(slot: UInt8, feature: Feature) -> [UInt8] {
        request(slot: slot, featureIndex: 0, function: 0, params: [UInt8(feature.rawValue >> 8), UInt8(feature.rawValue & 0xFF)])
    }

    enum Reply: Equatable {
        /// The reply's parameter bytes.
        case answer([UInt8])
        /// An error code: from the receiver (HID++ 1.0, such as an empty slot or a device that's
        /// off) or from the device (HID++ 2.0).
        case error(UInt8)
    }

    /// What `report` says about `request`, or nil if it's about something else.
    static func reply(to request: [UInt8], in report: [UInt8]) -> Reply? {
        guard report.count >= 7, request.count >= 4, report[1] == request[1] else { return nil }
        // Errors repeat the request's feature index and function byte after a marker: 0x8F from
        // the receiver, 0xFF from the device.
        if report[2] == 0x8F || report[2] == 0xFF {
            return report[3] == request[2] && report[4] == request[3] ? .error(report[5]) : nil
        }
        guard report[0] == longReportID, report.count >= longLength, report[2] == request[2], report[3] == request[3] else { return nil }
        return .answer(Array(report[4...]))
    }

    /// The index the root feature gave, or nil when the device lacks the feature.
    static func featureIndex(from params: [UInt8]) -> UInt8? {
        guard let index = params.first, index != 0 else { return nil }
        return index
    }

    /// One chunk of a device's name (DeviceName function 1), cut to the length still missing.
    static func nameChunk(from params: [UInt8], remaining: Int) -> [UInt8] {
        Array(params.prefix(max(0, remaining)))
    }

    /// UnifiedBattery (0x1004) getStatus.
    static func unifiedBattery(from params: [UInt8]) -> Battery? {
        guard params.count >= 4 else { return nil }
        // A device that reports only a level gives 0 for the percentage.
        let percent = params[0] > 0 && params[0] <= 100 ? Int(params[0]) : nil
        let level: Battery.Level? = switch params[1] {
        case let bits where bits & 0x08 != 0: .full
        case let bits where bits & 0x04 != 0: .good
        case let bits where bits & 0x02 != 0: .low
        case let bits where bits & 0x01 != 0: .critical
        default: nil
        }
        let charging: Battery.Charging = switch params[2] {
        case 0: .discharging
        case 1: .charging
        case 2: .chargingSlowly
        case 3: .charged
        default: .error
        }
        let power: Battery.Power? = switch params[3] {
        case 0: .unplugged
        case 1: .wired
        case 2: .wireless
        default: nil
        }
        return Battery(percent: percent, level: level, charging: charging, power: power)
    }

    /// BatteryStatus (0x1000) getBatteryLevelStatus, which older devices have instead.
    static func batteryStatus(from params: [UInt8]) -> Battery? {
        guard params.count >= 3 else { return nil }
        let percent = params[0] > 0 && params[0] <= 100 ? Int(params[0]) : nil
        let charging: Battery.Charging = switch params[2] {
        case 0: .discharging
        case 1, 2: .charging
        case 3: .charged
        case 4: .chargingSlowly
        default: .error
        }
        return Battery(percent: percent, level: nil, charging: charging, power: nil)
    }
}

struct Battery: Equatable {
    enum Level: String { case critical = "Critical", low = "Low", good = "Good", full = "Full" }
    enum Charging: String {
        case discharging = "On battery"
        case charging = "Charging"
        case chargingSlowly = "Charging slowly"
        case charged = "Charged"
        case error = "Charging error"
    }
    enum Power: String { case unplugged = "Unplugged", wired = "Plugged in", wireless = "On a wireless charger" }

    /// Nil when the device reports only a level.
    var percent: Int?
    var level: Level?
    var charging: Charging
    /// Nil when the device doesn't say.
    var power: Power?

    var isLow: Bool { percent.map { $0 <= 10 } ?? (level == .critical || level == .low) }
    var isCharging: Bool { charging == .charging || charging == .chargingSlowly }
    /// On a cable or a charger: charging, or full and still connected.
    var isPowered: Bool { isCharging || charging == .charged || power == .wired || power == .wireless }
    /// Low and not on power: the menu bar shows the charge, in red.
    var needsCharge: Bool { isLow && !isPowered }

    /// "86%", or the level for a device without a percentage.
    var summary: String { percent.map { "\($0)%" } ?? level?.rawValue ?? "?" }
    /// Everything it says, for the menu and `--status`: "86% · Good · On battery". The level only
    /// alongside a percentage: without one, the summary is the level.
    var details: String {
        [summary, percent == nil ? nil : level?.rawValue, charging.rawValue, power?.rawValue].compactMap { $0 }.joined(separator: " · ")
    }
}

/// What the device calls itself (DeviceName function 2).
enum DeviceKind: UInt8 {
    case keyboard = 0, remote, numpad, mouse, trackpad, trackball, presenter, receiver
    case other = 0xFF

    init(code: UInt8) { self = DeviceKind(rawValue: code) ?? .other }

    /// An SF Symbol for the menu bar.
    var symbolName: String {
        switch self {
        case .keyboard, .numpad: "keyboard"
        case .mouse, .trackball: "computermouse"
        case .trackpad: "rectangle.and.hand.point.up.left"
        default: "dot.radiowaves.left.and.right"
        }
    }
}
