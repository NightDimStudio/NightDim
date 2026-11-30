import Foundation
import CoreGraphics
import Darwin

/// Snapshot persisted to disk *before* dimming, so brightness can be restored on
/// the next launch if the app is killed or crashes while the screen is dark.
struct DimSnapshot: Codable {
    /// CGDirectDisplayID (UInt32) stored as String, since JSON object keys must
    /// be strings.
    var displays: [String: Float]
    var displayUUIDs: [String: String]?
    var keyboard: Float?

    init(displays: [CGDirectDisplayID: Float], keyboard: Float?) {
        self.displays = Dictionary(uniqueKeysWithValues: displays.compactMap {
            (0...1).contains($0.value) ? (String($0.key), $0.value) : nil
        })
        self.keyboard = keyboard.flatMap { (0...1).contains($0) ? $0 : nil }
    }

    var displayMap: [CGDirectDisplayID: Float] {
        displays.reduce(into: [:]) { result, pair in
            if let id = UInt32(pair.key), String(id) == pair.key, (0...1).contains(pair.value) {
                result[id] = pair.value
            }
        }
    }

    var isEmpty: Bool { displays.isEmpty && keyboard == nil }

    // Numeric IDs can be recycled after disconnect/reboot. For old snapshots
    // without UUIDs only the original numeric mapping is available.
    func currentID(_ original: CGDirectDisplayID, using live: [CGDirectDisplayID: String]) -> CGDirectDisplayID? {
        guard let uuid = displayUUIDs?[String(original)] else { return original }
        let matches = live.filter { $0.value == uuid }
        return matches.count == 1 ? matches.first?.key : nil
    }
}

final class PersistedState {
    static let shared = PersistedState(url: FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.nightdim.NightDim/restore.json"))
    private let key = "com.nightdim.activeSnapshot"
    private let url: URL
    private let defaults: UserDefaults

    init(url: URL, defaults: UserDefaults = .standard) {
        self.url = url
        self.defaults = defaults
    }

    // A Debug build and the installed app may both run. Never let either
    // recover or overwrite the other's live snapshot. A crash releases flock.
    private var descriptor: Int32 = -1

    func claim() -> Bool {
        if descriptor >= 0 { return true }
        let directory = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
        } catch { return false }
        let fd = open(directory.appendingPathComponent("session.lock").path,
                      O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { return false }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); return false }
        descriptor = fd
        return true
    }

    func release() {
        if descriptor >= 0 { close(descriptor); descriptor = -1 }
    }

    deinit { release() }

    func save(_ snapshot: DimSnapshot) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
            return true
        } catch {
            NSLog("[NightDim] Cannot write brightness recovery file.")
            return false
        }
    }

    func load() -> DimSnapshot? {
        // Also recover snapshots created by older builds.
        guard let data = (try? Data(contentsOf: url)) ?? defaults.data(forKey: key),
              let raw = try? JSONDecoder().decode(DimSnapshot.self, from: data) else { return nil }
        var snap = DimSnapshot(displays: raw.displayMap, keyboard: raw.keyboard)
        snap.displayUUIDs = raw.displayUUIDs
        return snap
    }

    func clear() -> Bool {
        defaults.removeObject(forKey: key)
        do { try FileManager.default.removeItem(at: url) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError {}
        catch { NSLog("[NightDim] Cannot remove brightness recovery file."); return false }
        return true
    }
}
