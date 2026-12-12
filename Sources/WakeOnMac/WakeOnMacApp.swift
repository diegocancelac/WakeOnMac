// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@main
struct WakeOnMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    // The menu bar extra is the only scene. The editor and discovery windows
    // are AppKit windows created on demand by WindowPresenter, so no window
    // can open at launch or be restored from a previous session.
    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environmentObject(model)
        } label: {
            Image(nsImage: MenuBarIcon.image)
                .accessibilityLabel("WakeOnMac")
        }
        .menuBarExtraStyle(.window)
    }
}
