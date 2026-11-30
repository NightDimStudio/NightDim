import AppKit
import ApplicationServices

enum Permissions {
    /// Accessibility is required for an *active* `CGEventTap` (the kind that can
    /// swallow the dismiss keystroke). Pass `prompt: true` to surface the system
    /// "grant access" dialog the first time.
    ///
    /// TCC only reliably remembers the grant for a **signed app with a stable
    /// bundle identity** — which is why this ships as an Xcode app target rather
    /// than a bare SwiftPM executable.
    static func hasAccessibility(prompt: Bool) -> Bool {
        // Key string is "AXTrustedCheckOptionPrompt". We use the literal rather than
        // the `kAXTrustedCheckOptionPrompt` constant to avoid the Unmanaged<CFString>
        // import differences that bite across SDK versions.
        let options = ["AXTrustedCheckOptionPrompt" as CFString: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings → Privacy & Security → Accessibility.
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
