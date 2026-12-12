// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import ServiceManagement

/// "Open at Login", through `SMAppService.mainApp` (macOS 13).
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var isEnabled = false
    /// Registered, but the user still has to allow it in System Settings.
    @Published private(set) var needsApproval = false

    /// Only an app bundle can register itself; running from Xcode or
    /// `swift run` it cannot.
    let isAvailable = Bundle.main.bundleURL.pathExtension == "app"

    init() {
        refresh()
    }

    /// Reads the current state, which the user can also change in System
    /// Settings. Called each time the panel opens.
    func refresh() {
        guard isAvailable else { return }
        let status = SMAppService.mainApp.status
        isEnabled = status == .enabled
        needsApproval = status == .requiresApproval
    }

    func setEnabled(_ enabled: Bool) throws {
        guard isAvailable else { return }
        defer { refresh() }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
        if needsApproval || SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
