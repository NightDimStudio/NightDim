import Foundation
import ServiceManagement

/// Launch at login via `SMAppService` (macOS 13+). No login-item helper bundle or
/// privileged helper needed — `SMAppService.mainApp` registers the app itself.
enum LaunchAtLogin {
    static var isEnabled: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        do {
            if enabled {
                if !isEnabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if isEnabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            if enabled && SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
            return true
        } catch {
            NSLog("[NightDim] LaunchAtLogin failed: \(error.localizedDescription)")
            return false
        }
    }
}
