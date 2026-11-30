import Foundation
import CoreGraphics

// Real coordinator, simulated hardware/time. Never requests access or dims the host.
final class Rig {
    var screen: Float = 0.8
    var keyboard: Float? = 0.6
    var journal: DimSnapshot?
    var armed = true
    var canSave = true
    var permitted = true
    var ignoreKeyboard = false
    var rejectKeyboard = false
    var writes: [Float] = []
    var rejectScreen = false
    var input: (() -> Void)?
    var finishFade: (() -> Void)?
    var delayed: [() -> Void] = []
    var alerts = 0

    lazy var coordinator = NightModeCoordinator(io: .init(
        permitted: { self.permitted },
        readDisplays: { [1: self.screen] },
        writeDisplay: { id, value in
            guard id == 1, !self.rejectScreen else { return false }
            self.screen = value; return true
        },
        readKeyboard: { self.keyboard },
        writeKeyboard: { value in
            self.writes.append(value)
            if self.rejectKeyboard { return false }
            if !self.ignoreKeyboard { self.keyboard = value }
            return true // Some devices acknowledge a write without applying it.
        },
        arm: { self.input = $0; return self.armed },
        stop: { self.input = nil },
        fade: { step, done in self.finishFade = { step(1); done() } },
        cancelFade: { self.finishFade = nil },
        later: { _, work in self.delayed.append(work) },
        load: { self.journal },
        save: { guard self.canSave else { return false }; self.journal = $0; return true },
        clear: { self.journal = nil; return true },
        notify: { _ in self.alerts += 1 }
    ))

    func dim() {
        coordinator.activate()
        finishFade?()
        precondition(screen == 0 && coordinator.isActive && journal != nil)
    }
    func wake() { input?(); finishFade?() }
    func settle() {
        var count = 0
        while !delayed.isEmpty {
            count += 1; precondition(count < 12)
            delayed.removeFirst()()
        }
    }
}

@main enum RestoreTests {
    static func main() throws {
        if CommandLine.arguments.contains("--probe") {
            // Read-only diagnostic; deliberately do not print IDs or brightness levels.
            print("Readable built-in keyboard:", KeyboardBacklightController().currentBrightness() != nil)
            print("Readable display:", !BrightnessController().snapshot().isEmpty)
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = root.appendingPathComponent("restore.json")
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite) }
        let a = PersistedState(url: url, defaults: defaults), b = PersistedState(url: url, defaults: defaults)
        precondition(a.claim() && !b.claim())
        precondition(a.save(.init(displays: [1: 0.5], keyboard: 0.6)))
        a.release()
        precondition(b.claim() && b.load()?.keyboard == 0.6 && b.clear() && b.load() == nil)
        b.release()
        let legacy = try JSONEncoder().encode(DimSnapshot(displays: [5: 0.7], keyboard: nil))
        defaults.set(legacy, forKey: "com.nightdim.activeSnapshot")
        precondition(a.load()?.displayMap[5] == 0.7 && a.clear() && a.load() == nil)
        var moved = DimSnapshot(displays: [7: 0.4], keyboard: nil)
        moved.displayUUIDs = ["7": "original"]
        precondition(a.save(moved))
        precondition(a.load()?.currentID(7, using: [7: "other", 5: "original"]) == 5)
        precondition(a.load()?.currentID(7, using: [7: "other"]) == nil)
        let wake = Rig()
        wake.dim()
        wake.ignoreKeyboard = true
        wake.wake()
        precondition(wake.screen == 0.8 && wake.keyboard == 0 && wake.journal != nil)
        wake.ignoreKeyboard = false
        wake.settle()
        precondition(wake.keyboard == 0.6 && wake.journal == nil)

        let quit = Rig()
        quit.dim(); quit.input?() // quit during the wake ramp
        precondition(quit.journal != nil)
        quit.coordinator.activate() // must not snapshot partially restored levels
        quit.coordinator.deactivate(animated: false)
        quit.settle()
        precondition(quit.screen == 0.8 && quit.keyboard == 0.6 && quit.journal == nil)

        let fail = Rig()
        fail.dim(); fail.ignoreKeyboard = true; fail.wake(); fail.settle()
        precondition(fail.journal?.keyboard == 0.6 && fail.journal?.displays.isEmpty == true)
        fail.screen = 0.4 // recovery must not overwrite a successful component
        let restart = Rig()
        restart.journal = fail.journal; restart.screen = fail.screen; restart.keyboard = 0
        restart.coordinator.recoverFromUncleanShutdown(); restart.settle()
        precondition(restart.screen == 0.4 && restart.keyboard == 0.6 && restart.journal == nil)

        for start in [Float?.none, 0] {
            let rig = Rig()
            rig.keyboard = start; rig.dim(); rig.wake(); rig.settle()
            precondition(rig.keyboard == start && rig.journal == nil)
            precondition(rig.writes.isEmpty)
        }
        let rejected = Rig()
        rejected.rejectKeyboard = true
        rejected.dim(); rejected.keyboard = 0.3; rejected.wake(); rejected.settle()
        precondition(rejected.writes == [0] && rejected.keyboard == 0.3 && rejected.journal == nil)
        for mode in 0..<3 {
            let rig = Rig()
            rig.permitted = mode != 0; rig.armed = mode != 1; rig.canSave = mode != 2
            rig.coordinator.activate(); rig.finishFade?()
            precondition(!rig.coordinator.isActive && rig.journal == nil &&
                         rig.screen == 0.8 && rig.keyboard == 0.6)
        }
        let unplug = Rig()
        unplug.dim(); unplug.rejectScreen = true; unplug.wake(); unplug.settle()
        precondition(unplug.journal?.displayMap[1] == 0.8 && unplug.journal?.keyboard == nil)
        print("Restore scenarios passed.")
    }
}
