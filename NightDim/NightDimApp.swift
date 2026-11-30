import AppKit

// Menu-bar-only app: we drive NSApplication directly rather than using a SwiftUI
// `App`/`MenuBarExtra`, because we need fine-grained control over the status-item
// button — distinguishing left vs. right click, swallowing global input, etc.
//
// `LSUIElement` in Info.plist keeps us out of the Dock and app switcher;
// `.accessory` activation policy is the belt-and-suspenders equivalent in code.
@main
enum NightDimApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retainedDelegate = delegate          // NSApplication.delegate is a *weak* reference.
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    /// Keeps the delegate alive for the lifetime of the process.
    private static var retainedDelegate: AppDelegate?
}
