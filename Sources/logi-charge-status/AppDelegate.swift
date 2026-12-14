import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let monitor = BatteryMonitor()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Updates.shared.start()
        Updates.shared.onChange = { [weak self] in self?.updateButton() }
        statusItem.button?.imagePosition = .imageLeading
        menu.delegate = self
        statusItem.menu = menu
        monitor.onChange = { [weak self] in
            self?.updateButton()
            self?.rebuildMenu()
        }
        monitor.start()
        updateButton()
        // Batteries drain slowly; a read every five minutes keeps the number current enough.
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.monitor.refresh() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.monitor.refresh() }
        }
    }

    // MARK: - Menu bar

    private func updateButton() {
        guard let button = statusItem.button else { return }
        let shown = DeviceStatus.shown(in: monitor.devices)
        let symbol = shown?.kind.symbolName ?? DeviceKind.mouse.symbolName
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: DeviceKind.other.symbolName, accessibilityDescription: nil)
        var text = shown?.battery.summary ?? ""
        if shown?.battery.isCharging == true { text += " ⚡︎" }
        if Updates.shared.waitingVersion != nil { text += " •" }
        let font = NSFont.menuBarFont(ofSize: 0)
        var attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular)]
        if shown?.battery.isLow == true, shown?.battery.isCharging == false { attributes[.foregroundColor] = NSColor.systemRed }
        button.attributedTitle = NSAttributedString(string: text.isEmpty ? "" : " " + text, attributes: attributes)
        button.appearsDisabled = shown.map { !$0.isResponding } ?? true
        button.toolTip = shown.map { "\($0.name): \($0.battery.summary)" } ?? "No Logitech device found"
    }

    // MARK: - Menu

    func menuWillOpen(_ menu: NSMenu) {
        rebuildMenu()
        monitor.refresh()
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        if monitor.devices.isEmpty {
            menu.addItem(info(monitor.openFailure == nil ? "No Logitech receiver or device found" : "Couldn't open the Logitech receiver"))
            if monitor.openFailure == kIOReturnNotPermitted {
                menu.addItem(action("Allow Input Monitoring…", #selector(openInputMonitoring)))
            }
        }
        for device in monitor.devices {
            let name = info(device.name, primary: true)
            name.image = NSImage(systemSymbolName: device.kind.symbolName, accessibilityDescription: nil)
            menu.addItem(name)
            let battery = device.battery
            // The level only alongside a percentage: without one, the summary is the level.
            let level: String? = battery.percent == nil ? nil : battery.level?.rawValue
            let parts: [String?] = [battery.summary, level, battery.charging.rawValue, battery.power?.rawValue]
            menu.addItem(info(parts.compactMap { $0 }.joined(separator: " · ")))
            let age = RelativeDateTimeFormatter().localizedString(for: device.updated, relativeTo: .now)
            menu.addItem(info(device.isResponding ? "\(device.receiver), slot \(device.slot) · read \(age)" : "Not responding (asleep or off) · read \(age)"))
            menu.addItem(.separator())
        }
        if monitor.devices.isEmpty { menu.addItem(.separator()) }

        menu.addItem(action("Refresh", #selector(refresh), key: "r"))
        let login = action("Launch at Login", #selector(toggleLaunchAtLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        if Updates.shared.isAvailable {
            let title = Updates.shared.waitingVersion.map { "Update to \($0)…" } ?? "Check for Updates…"
            menu.addItem(action(title, #selector(checkForUpdates)))
        }
        menu.addItem(.separator())
        menu.addItem(action("About logi-charge-status", #selector(about)))
        menu.addItem(action("Quit", #selector(NSApplication.terminate(_:)), key: "q", target: NSApp))
    }

    /// A line of status: not clickable, drawn in the menu's text colors rather than dimmed.
    private func info(_ text: String, primary: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.attributedTitle = NSAttributedString(string: text, attributes: [
            .font: primary ? NSFont.menuFont(ofSize: 0) : NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: primary ? NSColor.labelColor : NSColor.secondaryLabelColor,
        ])
        item.isEnabled = false
        if !primary { item.indentationLevel = 1 }
        return item
    }

    private func action(_ title: String, _ selector: Selector, key: String = "", target: AnyObject? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = target ?? self
        return item
    }

    @objc private func refresh() { monitor.refresh() }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            log.error("Launch at login: \(error.localizedDescription, privacy: .public)")
        }
    }

    @objc private func checkForUpdates() { Updates.shared.checkForUpdates() }

    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: Self.credits])
    }

    /// The website and contact address, as links, under the version in the About window.
    static var credits: NSAttributedString {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: centered]
        let credits = NSMutableAttributedString()
        for (title, link) in [("logi-charge-status.jesse.id", "https://logi-charge-status.jesse.id"), ("contact@jesse.id", "mailto:contact@jesse.id")] {
            if credits.length > 0 { credits.append(NSAttributedString(string: "\n", attributes: style)) }
            credits.append(NSAttributedString(string: title, attributes: style.merging([.link: URL(string: link)!]) { $1 }))
        }
        return credits
    }

    @objc private func openInputMonitoring() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }
}
