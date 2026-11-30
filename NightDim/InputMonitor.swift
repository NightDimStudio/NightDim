import AppKit
import CoreGraphics

/// Detects the first user input after Night Mode is armed, using an **active**
/// `CGEventTap`. An active tap (`.defaultTap`) lets the callback return `nil` to
/// *swallow* the triggering event, so the dismiss keystroke doesn't type a
/// character and the dismiss click doesn't hit whatever is under the pointer.
///
/// Requires **Accessibility** permission. (A listen-only tap would need only
/// "Input Monitoring", but listen-only taps cannot swallow events — so we use the
/// active variant.) `NSEvent.addGlobalMonitorForEvents` was rejected for the same
/// reason: it is observe-only and cannot consume the event.
final class InputMonitor {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var onInput: (() -> Void)?
    private var armTime = DispatchTime.now()
    private var fired = false

    /// Events that count as "the user is back".
    private static let eventMask: CGEventMask = {
        let types: [CGEventType] = [
            .keyDown, .flagsChanged,
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
            .leftMouseDragged, .rightMouseDragged,
            .mouseMoved, .scrollWheel
        ]
        return types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
    }()

    /// Grace period so the gesture that *activated* Night Mode (and its trailing
    /// events, e.g. the mouse settling after a click) doesn't instantly dismiss it.
    private let graceInterval: TimeInterval = 0.4

    /// Returns false if the tap couldn't be created — almost always because
    /// Accessibility permission is missing.
    @discardableResult
    func start(onInput: @escaping () -> Void) -> Bool {
        stop()
        self.onInput = onInput
        self.fired = false
        self.armTime = .now() + graceInterval

        // C function pointer: no captures allowed, so we route through `refcon`.
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue()
            return monitor.handle(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,            // active tap → may return nil to swallow
            eventsOfInterest: Self.eventMask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            self.onInput = nil
            return false
        }

        eventTap = tap
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            stop()
            return false
        }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        guard CGEvent.tapIsEnabled(tap: tap) else { stop(); return false }
        return true
    }

    func stop() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        if let tap = eventTap { CFMachPortInvalidate(tap) }
        eventTap = nil
        onInput = nil
    }

    /// Runs on the main run loop (where the tap source is attached).
    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Fail open: restore rather than leaving the user dark with a broken tap.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if !fired {
                fired = true
                let callback = onInput
                DispatchQueue.main.async { callback?() }
            }
            return Unmanaged.passUnretained(event)
        }

        // During the grace window (or after we've already fired) pass events through.
        if fired || (type == .mouseMoved && DispatchTime.now() < armTime) {
            return Unmanaged.passUnretained(event)
        }

        fired = true
        let callback = onInput
        // Defer so we don't tear down the tap from inside its own callback.
        DispatchQueue.main.async { callback?() }
        return nil   // swallow the triggering event
    }
}
