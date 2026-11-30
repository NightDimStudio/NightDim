import SwiftUI
import AppKit

// ─────────────────────────────────────────────────────────────────────────────
//  SwiftUI MenuBarExtra variant
// ─────────────────────────────────────────────────────────────────────────────
//
//  An alternative entry point that uses SwiftUI's `MenuBarExtra` (macOS 13+)
//  instead of the AppKit `NSStatusItem` in NightDimApp.swift / MenuBarController.
//
//  It reuses ALL of the shared engine unchanged: NightModeCoordinator,
//  BrightnessController, KeyboardBacklightController, InputMonitor, Fader,
//  Permissions, LaunchAtLogin, PersistedState (+ the Obj-C shim).
//
//  TRADEOFF vs. the AppKit version: with `MenuBarExtra` a click on the icon opens
//  the menu — you cannot make a left-click *instantly* activate Night Mode while a
//  right-click opens a menu (that distinction needs the NSStatusItem button's
//  target/action, which SwiftUI doesn't expose). So here the first menu item is
//  "Activate Night Mode". Everything else is identical.
//
//  See Variants/SwiftUIMenuBarExtra/README.md for how to build this variant.
// ─────────────────────────────────────────────────────────────────────────────

/// Single shared coordinator so the app delegate (crash recovery + signal
/// handlers) and the MenuBarExtra UI operate on the same instance.
enum NightDimShared {
    static let coordinator = NightModeCoordinator()
}

@main
struct NightDimSwiftUIApp: App {
    @NSApplicationDelegateAdaptor(SwiftUIAppDelegate.self) private var delegate
    @StateObject private var coordinator = NightDimShared.coordinator

    var body: some Scene {
        MenuBarExtra("NightDim", systemImage: "lightbulb.slash.fill") {
            Button(coordinator.needsRetry ? "Retry Brightness Restore" :
                    (coordinator.isActive ? "Exit Night Mode" : "Activate Night Mode")) {
                coordinator.toggle()
            }
            .keyboardShortcut("d")
            if coordinator.needsRetry {
                Button("Forget Unfinished Restore...") { coordinator.forgetUnfinishedRestore() }
            }

            Divider()

            Toggle("Launch at Login", isOn: launchAtLogin)

            Divider()

            Button("Quit NightDim") {
                coordinator.deactivate(animated: false)   // restore instantly
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }

    /// Reads/writes the SMAppService login-item state on demand.
    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { LaunchAtLogin.isEnabled },
            set: { LaunchAtLogin.setEnabled($0) }
        )
    }
}

/// Mirrors the AppKit AppDelegate's lifecycle responsibilities: restore brightness
/// after an unclean shutdown, and on quit / SIGTERM / SIGINT.
final class SwiftUIAppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        MoveToApplications.offerIfNeeded()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NightDimShared.coordinator.recoverFromUncleanShutdown()
        installSignalHandlers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        NightDimShared.coordinator.deactivate(animated: false)
    }

    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                NightDimShared.coordinator.deactivate(animated: false)
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}
