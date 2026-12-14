import AppKit
import SwiftUI

/// The About window: the app's icon, name, version, website, contact address, and copyright. Its
/// own window rather than AppKit's standard About panel, which can't be brought up over other apps
/// (see `showFromMenuBar`).
@MainActor
final class AboutWindowController: NSWindowController {
    init() {
        let window = AboutPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "About logi-charge-status"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        super.init(window: window)
        let host = NSHostingController(rootView: AboutView())
        host.sizingOptions = .preferredContentSize
        window.contentViewController = host
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show() {
        window?.showFromMenuBar()
    }
}

/// Closes on Escape and Command-W. A menu bar app has no main menu, so no File > Close to send Command-W.
final class AboutPanel: NSWindow {
    override func cancelOperation(_ sender: Any?) { close() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct AboutView: View {
    static let website = URL(string: "https://logi-charge-status.jesse.id")!
    static let email = "contact@jesse.id"

    /// The app's Info.plist, for its version and copyright.
    var info: [String: Any] = Bundle.main.infoDictionary ?? [:]

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("logi-charge-status")
                .font(.system(size: 22, weight: .bold))
                .padding(.top, 12)
            if let version = info["CFBundleShortVersionString"] as? String {
                Text("Version \(version)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            VStack(spacing: 4) {
                Link("logi-charge-status.jesse.id", destination: Self.website)
                Link(Self.email, destination: URL(string: "mailto:\(Self.email)")!)
            }
            .font(.system(size: 12))
            .padding(.top, 18)
            if let copyright = info["NSHumanReadableCopyright"] as? String {
                Text(copyright)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 24)
            }
        }
        // Room at the top for the window's close button.
        .padding(.top, 40)
        .padding(.bottom, 32)
        .padding(.horizontal, 24)
        .frame(width: 380)
    }
}

extension NSWindow {
    /// Brings the window to the front from the menu bar. Since macOS 14, activating the app is only a
    /// request, which the system can turn down or grant late while the status menu is still closing;
    /// the window then opens behind the frontmost app, so the click seems to do nothing. Ordering it
    /// front regardless brings it up either way, and it becomes key once the app activates or it's clicked.
    func showFromMenuBar() {
        NSApp.activate()
        if !isVisible { center() }
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }
}
