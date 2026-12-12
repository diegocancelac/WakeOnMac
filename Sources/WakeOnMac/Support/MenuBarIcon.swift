// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit

/// The menu bar glyph: a lightning bolt with network waves, drawn as a
/// template image so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    /// Set to `true` to use the `bolt.fill` symbol instead of the custom glyph.
    static let usesSystemSymbol = false

    static let image: NSImage = {
        if usesSystemSymbol,
           let symbol = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "WakeOnMac") {
            symbol.isTemplate = true
            return symbol
        }
        return glyph
    }()

    /// 18 × 16 pt, drawn at whatever scale the menu bar needs.
    private static let glyph: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: true) { _ in
            NSColor.black.setFill()
            NSColor.black.setStroke()

            let bolt = NSBezierPath()
            bolt.move(to: NSPoint(x: 7.0, y: 0.5))
            bolt.line(to: NSPoint(x: 1.0, y: 9.0))
            bolt.line(to: NSPoint(x: 5.0, y: 9.0))
            bolt.line(to: NSPoint(x: 4.0, y: 15.5))
            bolt.line(to: NSPoint(x: 10.0, y: 6.0))
            bolt.line(to: NSPoint(x: 6.0, y: 6.0))
            bolt.close()
            bolt.fill()

            let center = NSPoint(x: 11.0, y: 14.0)
            for (radius, endAngle) in [(3.6, 0.0), (6.6, -15.0)] as [(CGFloat, CGFloat)] {
                let wave = NSBezierPath()
                wave.appendArc(withCenter: center, radius: radius,
                               startAngle: -85, endAngle: endAngle, clockwise: false)
                wave.lineWidth = 1.8
                wave.lineCapStyle = .round
                wave.stroke()
            }

            NSBezierPath(ovalIn: NSRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "WakeOnMac"
        return image
    }()
}
