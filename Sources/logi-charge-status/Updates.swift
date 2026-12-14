import AppKit
import Sparkle

/// Updates through Sparkle, from the appcast Info.plist names (`SUFeedURL`), which must be signed with
/// the key whose public half is `SUPublicEDKey`. A build without both doesn't update itself.
@MainActor
final class Updates: NSObject {
    static let shared = Updates()

    /// Whether this build updates itself at all.
    private(set) var isAvailable = false
    /// A version a scheduled check found, which the menu offers until the user looks at it.
    private(set) var waitingVersion: String?
    var onChange: (() -> Void)?

    private var controller: SPUStandardUpdaterController?

    func start() {
        guard controller == nil, Self.isConfigured(Bundle.main.infoDictionary ?? [:]) else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        isAvailable = true
    }

    /// Whether `info` names a feed and the key its updates are signed with.
    nonisolated static func isConfigured(_ info: [String: Any]) -> Bool {
        let feed = (info["SUFeedURL"] as? String).flatMap(URL.init(string:))
        let key = info["SUPublicEDKey"] as? String
        return feed?.scheme == "https" && key?.isEmpty == false
    }

    /// Checks now, showing Sparkle's window with the result.
    func checkForUpdates() {
        // A menu bar app isn't in front on its own, and Sparkle's window would open behind others.
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }

    private func setWaiting(_ version: String?) {
        waitingVersion = version
        onChange?()
    }
}

extension Updates: SPUUpdaterDelegate {
    /// Debug builds come from source and check only when asked, so they're never offered a release
    /// over themselves.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        #if DEBUG
        if updateCheck == .updatesInBackground {
            throw NSError(domain: "logi-charge-status.Updates", code: 1, userInfo: [NSLocalizedDescriptionKey: "Debug builds don't check on their own."])
        }
        #endif
    }
}

/// Gentle reminders: a menu bar app is never the active app, so an update found in the background is
/// offered in the menu rather than in a window that would open behind others.
extension Updates: @preconcurrency SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { setWaiting(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        setWaiting(nil)
    }

    func standardUserDriverWillFinishUpdateSession() {
        setWaiting(nil)
    }
}
