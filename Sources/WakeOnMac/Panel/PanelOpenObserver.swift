// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

/// Calls `onOpen` every time the panel window is shown.
///
/// The menu bar extra keeps its window between openings, so `onAppear`
/// alone does not fire each time. This watches the window itself: it
/// becoming key or becoming visible again. Several calls for one opening
/// are fine; the model ignores a refresh while one is running.
struct PanelOpenObserver: NSViewRepresentable {
    let onOpen: () -> Void

    func makeNSView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onOpen = onOpen
        return view
    }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onOpen = onOpen
    }

    final class ObserverView: NSView {
        var onOpen: (() -> Void)?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }

            let center = NotificationCenter.default
            observers.append(center.addObserver(forName: NSWindow.didBecomeKeyNotification,
                                                object: window, queue: .main) { [weak self] _ in
                self?.onOpen?()
            })
            observers.append(center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification,
                                                object: window, queue: .main) { [weak self, weak window] _ in
                if window?.occlusionState.contains(.visible) == true {
                    self?.onOpen?()
                }
            })
            if window.isVisible {
                onOpen?()
            }
        }

        deinit {
            observers.forEach(NotificationCenter.default.removeObserver)
        }
    }
}
