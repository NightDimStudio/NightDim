import AppKit
import Combine

/// Main-run-loop dependencies, replaceable without changing a real device in tests.
struct DimIO {
    var permitted: () -> Bool
    var readDisplays: () -> [CGDirectDisplayID: Float]
    var writeDisplay: (CGDirectDisplayID, Float) -> Bool
    var readKeyboard: () -> Float?
    var writeKeyboard: (Float) -> Bool
    var arm: (@escaping () -> Void) -> Bool
    var stop: () -> Void
    var fade: (@escaping (Double) -> Void, @escaping () -> Void) -> Void
    var cancelFade: () -> Void
    var later: (TimeInterval, @escaping () -> Void) -> Void
    var load: () -> DimSnapshot?
    var save: (DimSnapshot) -> Bool
    var clear: () -> Bool
    var notify: (String) -> Void
    var claim: () -> Bool = { true }
    var release: () -> Void = {}
    var confirmForget: () -> Bool = { false }
    var identities: () -> [CGDirectDisplayID: String] = { [:] }

    static func live() -> Self {
        let screen = BrightnessController(), keyboard = KeyboardBacklightController()
        let input = InputMonitor(), fader = Fader()
        let store = PersistedState.shared
        return Self(permitted: {
            if Permissions.hasAccessibility(prompt: true) { return true }
            Permissions.openAccessibilitySettings()
            return false
        }, readDisplays: screen.snapshot, writeDisplay: { screen.setBrightness($1, for: $0) },
        readKeyboard: keyboard.currentBrightness, writeKeyboard: keyboard.setBrightness,
        arm: input.start, stop: input.stop,
        fade: { fader.run(duration: 0.3, onStep: $0, completion: $1) },
        cancelFade: fader.cancel, later: { delay, action in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: action)
        }, load: store.load, save: store.save, clear: store.clear,
        notify: { message in
            let alert = NSAlert()
            alert.messageText = "NightDim"
            alert.informativeText = message
            alert.runModal()
        }, claim: store.claim, release: store.release, confirmForget: {
            let alert = NSAlert()
            alert.messageText = "Forget the unfinished restore?"
            alert.informativeText = "Use this if you have adjusted brightness yourself or permanently disconnected a display. No hardware settings will be changed."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Forget")
            return alert.runModal() == .alertSecondButtonReturn
        }, identities: screen.identities)
    }
}

final class NightModeCoordinator: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var needsRetry = false
    private var dimmedDisplays = Set<CGDirectDisplayID>()
    private var restoring = false
    private var generation = 0
    private var pending: DimSnapshot?
    private let io: DimIO

    init(io: DimIO) { self.io = io }

    private var observers: [NSObjectProtocol] = []

    convenience init() {
        self.init(io: .live())
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.deactivate(animated: false)
            })
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.recoverFromUncleanShutdown()
            })
        }
    }

    deinit {
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
    }

    func recoverFromUncleanShutdown() {
        guard !isActive, !restoring, io.claim() else { return }
        guard let snap = pending ?? io.load() else { io.release(); return }
        pending = snap
        restore(animated: false, allowRetry: true)
    }

    func toggle() { isActive ? deactivate() : activate() }

    func forgetUnfinishedRestore() {
        guard needsRetry, !isActive, !restoring, io.confirmForget() else { return }
        guard io.clear() else { io.notify("Cannot remove the saved restore file."); return }
        pending = nil
        needsRetry = false
        io.release()
    }

    func activate() {
        guard !isActive, !restoring else { return }
        guard io.claim() else {
            io.notify("Another copy is using Night Mode, or the recovery folder is unavailable.")
            return
        }
        if pending != nil || io.load() != nil {
            recoverFromUncleanShutdown()
            return
        }
        guard io.permitted() else { io.release(); return }
        var snap = DimSnapshot(displays: io.readDisplays(), keyboard: io.readKeyboard())
        snap.displayUUIDs = Dictionary(uniqueKeysWithValues: io.identities().compactMap { id, uuid in
            snap.displays[String(id)] != nil ? (String(id), uuid) : nil
        })
        if snap.keyboard == 0 { snap.keyboard = nil }
        guard !snap.isEmpty else {
            io.release()
            io.notify("No supported screen or keyboard brightness control is available.")
            return
        }
        generation += 1
        let session = generation
        guard io.arm({ [weak self] in
            guard let self, generation == session else { return }
            deactivate()
        }) else {
            io.release()
            io.notify("Could not monitor wake input. Check Accessibility permission, then reopen NightDim.")
            return
        }
        guard io.save(snap) else {
            io.stop()
            io.release()
            io.notify("Could not save your brightness levels. Nothing was dimmed.")
            return
        }
        // Do not flood the keyboard service with fractional writes. It is
        // independent of the visual fade and may still be waking on first input.
        if snap.keyboard != nil, !io.writeKeyboard(0) {
            snap.keyboard = nil
            _ = io.save(snap)
        }
        pending = snap
        dimmedDisplays.removeAll()
        isActive = true
        let starts = snap.displayMap
        io.fade({ [weak self] progress in
            guard let self, generation == session else { return }
            for (id, start) in starts where start > 0 {
                if io.writeDisplay(id, start * Float(1 - progress)) { dimmedDisplays.insert(id) }
            }
        }, { [weak self] in
            guard let self, generation == session, dimmedDisplays.isEmpty,
                  pending?.keyboard == nil else { return }
            deactivate(animated: false)
            io.notify("The connected hardware did not accept a brightness change.")
        })
    }

    func deactivate(animated: Bool = true) {
        guard pending != nil, !animated || isActive else { return }
        restore(animated: animated, allowRetry: animated)
    }

    private func restore(animated: Bool, allowRetry: Bool) {
        guard var snap = pending else { return }
        if isActive {
            snap.displays = snap.displays.filter { key, _ in UInt32(key).map(dimmedDisplays.contains) == true }
            pending = snap
        }
        needsRetry = false
        generation += 1
        let session = generation
        io.stop()
        io.cancelFade()
        restoring = true
        isActive = false
        if let target = snap.keyboard { _ = io.writeKeyboard(target) }

        let finish = { [weak self] in
            guard let self, self.generation == session else { return }
            // Verify keyboard readback after the service has had time to respond.
            // Quit/signal paths cannot depend on another run-loop turn.
            if allowRetry {
                self.io.later(0.18) { [weak self] in self?.verify(session, attemptsLeft: 4) }
            } else {
                self.verify(session, attemptsLeft: 0)
            }
        }
        guard animated else { finish(); return }
        let starts = io.readDisplays()
        let targets = snap.displayMap
        let live = io.identities()
        io.fade({ [weak self] progress in
            guard let self, generation == session else { return }
            for (original, target) in targets {
                guard let id = snap.currentID(original, using: live), let start = starts[id] else { continue }
                _ = io.writeDisplay(id, start + Float(progress) * (target - start))
            }
        }, finish)
    }

    private func verify(_ session: Int, attemptsLeft: Int) {
        guard generation == session, var left = pending else { return }
        let live = io.identities()
        for (original, target) in left.displayMap {
            guard let id = left.currentID(original, using: live), io.writeDisplay(id, target) else { continue }
            left.displays.removeValue(forKey: String(original))
            left.displayUUIDs?.removeValue(forKey: String(original))
        }
        if let target = left.keyboard {
            // Quantized keyboards may round a captured Float slightly. Never
            // accept "off" as confirmation of a previously positive level.
            if let actual = io.readKeyboard(), (target == 0) == (actual == 0),
               abs(actual - target) <= 0.005 {
                left.keyboard = nil
            } else if attemptsLeft > 0 {
                _ = io.writeKeyboard(target)
            }
        }
        if left.isEmpty {
            guard io.clear() else {
                pending = left
                _ = io.save(left)
                restoring = false
                needsRetry = true
                return
            }
            pending = nil
            restoring = false
            io.release()
        } else {
            pending = left
            _ = io.save(left)
            if attemptsLeft > 0 {
                io.later(0.35) { [weak self] in self?.verify(session, attemptsLeft: attemptsLeft - 1) }
            } else {
                restoring = false
                needsRetry = true
                NSLog("[NightDim] Brightness restore incomplete; saved for retry.")
            }
        }
    }
}
