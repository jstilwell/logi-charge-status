import Foundation
import IOKit.hid

/// The HID++ channel of one Logitech receiver, or of one device connected over Bluetooth: sends a
/// request, waits for its reply. Opened non-exclusively, so Logi Options+ and other apps keep working
/// alongside.
@MainActor
final class ReceiverChannel {
    enum Failure: Error { case notOpened(IOReturn), sendFailed(IOReturn), timedOut, closed, deviceError(UInt8) }

    let device: IOHIDDevice
    /// The receiver's or device's name ("USB Receiver", "MX Master 4"), and its location, which tells
    /// two apart.
    let name: String
    let locationID: Int
    /// Connected over Bluetooth rather than through a receiver.
    let isBluetooth: Bool
    /// Where devices answer: a receiver's six slots, or the one direct index.
    var slots: [UInt8] { isBluetooth ? [HIDPP.directIndex] : HIDPP.receiverSlots }

    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var pending: (request: [UInt8], token: Int, continuation: CheckedContinuation<[UInt8], Error>)?
    private var nextToken = 0

    init(device: IOHIDDevice) throws {
        self.device = device
        name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Receiver"
        locationID = IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? Int ?? 0
        isBluetooth = Self.isBluetooth(transport: IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String)
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            buffer.deallocate()
            throw Failure.notOpened(result)
        }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, _, _, _, _, report, length in
            guard let context else { return }
            let channel = Unmanaged<ReceiverChannel>.fromOpaque(context).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            // Scheduled on the main run loop below.
            MainActor.assumeIsolated { channel.received(bytes) }
        }, Unmanaged.passUnretained(self).toOpaque())
        // Common modes, so replies still arrive while the menu is open.
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    /// Receivers are USB; anything else carrying HID++ is the device itself, over Bluetooth
    /// ("Bluetooth Low Energy" or "Bluetooth").
    nonisolated static func isBluetooth(transport: String?) -> Bool {
        transport?.hasPrefix("Bluetooth") == true
    }

    /// Stops listening; a request still waiting fails. Call before letting go of the channel.
    func close() {
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        finish(with: .failure(Failure.closed))
        buffer.deallocate()
    }

    /// Sends `request` and returns the reply's parameters. One request at a time.
    func send(_ request: [UInt8], timeout: Duration = .seconds(2)) async throws -> [UInt8] {
        precondition(pending == nil, "one request at a time")
        nextToken += 1
        let token = nextToken
        return try await withCheckedThrowingContinuation { continuation in
            pending = (request, token, continuation)
            let result = request.withUnsafeBufferPointer {
                IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(request[0]), $0.baseAddress!, $0.count)
            }
            guard result == kIOReturnSuccess else { return finish(with: .failure(Failure.sendFailed(result))) }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: timeout)
                if self?.pending?.token == token { self?.finish(with: .failure(Failure.timedOut)) }
            }
        }
    }

    private func received(_ report: [UInt8]) {
        guard let pending, let reply = HIDPP.reply(to: pending.request, in: report) else { return }
        switch reply {
        case .answer(let params): finish(with: .success(params))
        case .error(let code): finish(with: .failure(Failure.deviceError(code)))
        }
    }

    private func finish(with result: Result<[UInt8], Error>) {
        guard let pending else { return }
        self.pending = nil
        pending.continuation.resume(with: result)
    }
}
