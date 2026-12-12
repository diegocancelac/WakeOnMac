// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Info.plist sets LSUIElement; this also keeps the app out of the
        // Dock when it runs from Xcode or `swift run` without a bundle.
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
