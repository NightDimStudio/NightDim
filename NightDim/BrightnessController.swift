import Foundation
import CoreGraphics
import ColorSync

/// Screen brightness via the private **DisplayServices** framework.
///
/// We resolve the symbols at runtime with `dlopen`/`dlsym` instead of linking the
/// framework directly. Two reasons:
///   1. The app still launches if Apple changes or removes these symbols on a
///      future macOS — the calls simply become no-ops instead of a load failure.
///   2. No private framework needs to be on the link line / in the project.
///
/// Why DisplayServices and not IOKit? `IODisplaySetFloatParameter` with
/// `kIODisplayBrightnessKey` still works on Intel, but **does nothing for the
/// built-in panel on Apple Silicon**. `DisplayServicesSetBrightness` drives the
/// internal display on both architectures, which is what we need.
///
/// External displays: `DisplayServicesSetBrightness` returns a non-zero error for
/// most of them (they need DDC/CI, which is out of scope). We just ignore those
/// failures and dim whatever responds.
final class BrightnessController {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let getFn: GetFn?
    private let setFn: SetFn?

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        let handle = dlopen(path, RTLD_NOW)   // intentionally never dlclose'd (app-lifetime)
        getFn = handle
            .flatMap { dlsym($0, "DisplayServicesGetBrightness") }
            .map { unsafeBitCast($0, to: GetFn.self) }
        setFn = handle
            .flatMap { dlsym($0, "DisplayServicesSetBrightness") }
            .map { unsafeBitCast($0, to: SetFn.self) }
    }

    var isAvailable: Bool { getFn != nil && setFn != nil }

    func brightness(for display: CGDirectDisplayID) -> Float? {
        guard let getFn else { return nil }
        var value: Float = 0
        return getFn(display, &value) == 0 && (0...1).contains(value) ? value : nil
    }

    @discardableResult
    func setBrightness(_ value: Float, for display: CGDirectDisplayID) -> Bool {
        guard let setFn else { return false }
        return setFn(display, max(0, min(1, value))) == 0
    }

    /// Every display currently online (built-in + any externals macOS reports).
    func activeDisplays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Capture current brightness for every display that reports a value.
    func snapshot() -> [CGDirectDisplayID: Float] {
        var result: [CGDirectDisplayID: Float] = [:]
        for id in activeDisplays() {
            if let level = brightness(for: id) { result[id] = level }
        }
        return result
    }

    func identities() -> [CGDirectDisplayID: String] {
        var result: [CGDirectDisplayID: String] = [:]
        for id in activeDisplays() {
            if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
                result[id] = CFUUIDCreateString(nil, uuid) as String
            }
        }
        return result
    }

}
