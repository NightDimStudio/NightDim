import AppKit
import Combine

/// Builds the status-bar item and its menu, and routes clicks:
///   • left-click            → toggle Night Mode immediately
///   • right- / control-click → open the menu
///
/// (A status item with a permanently-assigned `menu` would open the menu on *any*
/// click, so we attach the menu only for the right-click path and detach it again.)
final class MenuBarController {
    private let coordinator: NightModeCoordinator
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private var cancellable: AnyCancellable?

    private lazy var activateItem = NSMenuItem(
        title: "Activate Night Mode",
        action: #selector(activateFromMenu),
        keyEquivalent: ""
    )
    private lazy var launchItem = NSMenuItem(
        title: "Launch at Login",
        action: #selector(toggleLaunchAtLogin),
        keyEquivalent: ""
    )
    private lazy var forgetItem = NSMenuItem(title: "Forget Unfinished Restore...",
                                              action: #selector(forgetRestore), keyEquivalent: "")

    init(coordinator: NightModeCoordinator) {
        self.coordinator = coordinator
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureButton()
        buildMenu()
        observeState()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "lightbulb.slash.fill", accessibilityDescription: "NightDim")
        button.image?.isTemplate = true   // adapt to light/dark menu bar
        button.toolTip = "NightDim — click to dim, press any key to restore"
        button.target = self
        button.action = #selector(handleClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func buildMenu() {
        activateItem.target = self
        launchItem.target = self

        menu.addItem(activateItem)
        forgetItem.target = self
        menu.addItem(forgetItem)
        menu.addItem(.separator())
        menu.addItem(launchItem)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit NightDim", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        refreshMenu()
    }

    private func observeState() {
        cancellable = coordinator.$isActive
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshMenu() }
    }

    private func refreshMenu() {
        activateItem.title = coordinator.needsRetry ? "Retry Brightness Restore" :
            (coordinator.isActive ? "Exit Night Mode" : "Activate Night Mode")
        forgetItem.isHidden = !coordinator.needsRetry
        launchItem.state = LaunchAtLogin.isEnabled ? .on : .off
    }

    // MARK: - Actions

    @objc private func handleClick() {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
        if wantsMenu {
            showMenu()
        } else {
            coordinator.toggle()
        }
    }

    private func showMenu() {
        refreshMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)   // synchronously tracks the menu
        statusItem.menu = nil                  // detach so left-click keeps firing handleClick
    }

    @objc private func activateFromMenu() { coordinator.toggle() }

    @objc private func forgetRestore() { coordinator.forgetUnfinishedRestore() }

    @objc private func toggleLaunchAtLogin() {
        LaunchAtLogin.setEnabled(!LaunchAtLogin.isEnabled)
        refreshMenu()
    }

    @objc private func quit() {
        coordinator.deactivate(animated: false)   // restore instantly before exiting
        NSApp.terminate(nil)
    }
}
