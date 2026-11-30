import Foundation

/// Thin Swift wrapper over the app's Objective-C shim, which talks
/// to the private CoreBrightness `KeyboardBrightnessClient`. See
/// `KeyboardBrightnessShim.m` for the private-API details and rationale.
///
/// `isAvailable` is false on Macs without a backlit keyboard (and may no-op for
/// external keyboards). Note: macOS's *automatic* ambient-light backlight can
/// raise the level back up after we set it to 0 — see README "Known limitations".
final class KeyboardBacklightController {
    private var backlight = NDimKeyboardBacklightClient()

    var isAvailable: Bool { backlight.isAvailable }

    /// Current 0...1 level, or nil if unavailable.
    func currentBrightness() -> Float? {
        var value = backlight.currentBrightness()
        if !(0...1).contains(value) {
            // The service/device can be recreated across sleep or user switching.
            backlight = NDimKeyboardBacklightClient()
            value = backlight.currentBrightness()
        }
        return (0...1).contains(value) ? value : nil
    }

    @discardableResult
    func setBrightness(_ value: Float) -> Bool {
        guard (0...1).contains(value) else { return false }
        if backlight.isAvailable, backlight.setBrightness(value) { return true }
        backlight = NDimKeyboardBacklightClient()
        return backlight.isAvailable && backlight.setBrightness(value)
    }
}
