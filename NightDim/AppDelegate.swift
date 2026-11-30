import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let coordinator = NightModeCoordinator()
    private var menuBar: MenuBarController?
    private var signalSources: [DispatchSourceSignal] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Offer to relocate to /Applications if launched from elsewhere (DMG,
        // Downloads). If the user accepts, the app relaunches and this instance exits.
        MoveToApplications.offerIfNeeded()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // If a previous run was killed/crashed while the screen was dimmed, the
        // persisted snapshot lets us put brightness back before doing anything else.
        coordinator.recoverFromUncleanShutdown()
        menuBar = MenuBarController(coordinator: coordinator)
        installSignalHandlers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Normal quit path: restore brightness instantly (no fade to be cut off).
        coordinator.deactivate(animated: false)
    }

    /// Restore brightness on SIGTERM/SIGINT (e.g. `kill`, logout, Activity Monitor).
    ///
    /// We use GCD signal sources rather than raw `signal()` handlers: the handler
    /// block runs on the main queue, so it is safe to call non-async-signal-safe
    /// AppKit code (unlike a C signal handler, where almost nothing is legal).
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)   // ignore the default action so our source fires
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.coordinator.deactivate(animated: false)
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}
