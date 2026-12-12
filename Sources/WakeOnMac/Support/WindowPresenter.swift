// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// Shows SwiftUI content in plain AppKit windows created on demand.
///
/// SwiftUI `Window` scenes may open by themselves at launch on macOS 13 and
/// are restored after a relaunch; these windows exist only once requested.
@MainActor
final class WindowPresenter {
    enum ID: Hashable {
        case editor
        case discovery
    }

    private var windows: [ID: NSWindow] = [:]

    func show<Content: View>(id: ID, title: String, @ViewBuilder content: () -> Content) {
        let controller = NSHostingController(rootView: content())
        controller.sizingOptions = [.minSize, .intrinsicContentSize, .maxSize]

        let window: NSWindow
        if let existing = windows[id] {
            window = existing
            window.contentViewController = controller
        } else {
            window = NSWindow(contentViewController: controller)
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            window.collectionBehavior.insert(.moveToActiveSpace)
            windows[id] = window
        }
        window.title = title
        // The content must have a height of its own (no scrolling Form at
        // the root); the window takes exactly the size it asks for.
        window.setContentSize(controller.view.fittingSize)
        if !window.isVisible {
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close(id: ID) {
        windows[id]?.close()
    }

    /// The window for `id`, if it was ever shown. Used by tests.
    func window(for id: ID) -> NSWindow? {
        windows[id]
    }
}
