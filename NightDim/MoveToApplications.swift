import AppKit

/// Lightweight "move to /Applications" helper, in the spirit of LetsMove
/// (https://github.com/potionfactory/LetsMove).
///
/// On first launch from *outside* the Applications folder (e.g. the user opened
/// it straight from the DMG or Downloads instead of dragging it across), it offers
/// to relocate itself, then relaunches from /Applications.
///
/// This covers the common cases. For a maximally robust experience — admin
/// authorization to replace a locked existing copy, every Gatekeeper
/// "app translocation" edge case — consider vendoring the full LetsMove library.
enum MoveToApplications {

    static func offerIfNeeded() {
        guard shouldOffer() else { return }

        let alert = NSAlert()
        alert.messageText = "Move NightDim to the Applications folder?"
        alert.informativeText = "NightDim works best from your Applications folder. "
            + "Would you like to move it there now?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Move to Applications Folder")
        alert.addButton(withTitle: "Do Not Move")

        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        move()
    }

    // MARK: - Logic

    private static let applications = "/Applications"

    private static func shouldOffer() -> Bool {
        let path = Bundle.main.bundleURL.path

        // Already installed (system-wide or per-user Applications).
        if path.hasPrefix(applications + "/") { return false }
        if path.hasPrefix(NSHomeDirectory() + "/Applications/") { return false }

        // Don't nag while developing in Xcode (runs from DerivedData).
        if path.contains("/DerivedData/") || path.contains("/Build/Products/") { return false }

        return true
    }

    private static func move() {
        let source = Bundle.main.bundleURL
        let dest = URL(fileURLWithPath: applications)
            .appendingPathComponent("NightDim.app")
        let fm = FileManager.default

        do {
            if fm.fileExists(atPath: dest.path) {
                let alert = NSAlert()
                alert.messageText = "NightDim is already installed."
                alert.informativeText = "To update it, quit the installed copy and replace it in Finder. Your existing installation has not been changed."
                alert.runModal()
                return
            }
            try fm.copyItem(at: source, to: dest)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't move NightDim automatically."
            alert.informativeText = "Please drag NightDim into your Applications folder manually.\n\n"
                + error.localizedDescription
            alert.runModal()
            return
        }

        relaunch(at: dest)
    }

    private static func relaunch(at url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { application, _ in
            DispatchQueue.main.async {
                if application != nil {
                    NSApp.terminate(nil)
                } else {
                    let alert = NSAlert()
                    alert.messageText = "NightDim was copied but could not be opened."
                    alert.informativeText = "Quit this copy and open NightDim from Applications."
                    alert.runModal()
                }
            }
        }
    }
}
