// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A full-width button that looks and highlights like a menu item.
struct MenuRowButton: View {
    private let title: LocalizedStringKey
    private let shortcut: String?
    private let action: () -> Void

    init(_ title: LocalizedStringKey, shortcut: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.shortcut = shortcut
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let shortcut {
                    Text(verbatim: "⌘\(shortcut)")
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowButtonStyle())
    }
}

private struct MenuRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        MenuRowLabel(configuration: configuration)
    }

    private struct MenuRowLabel: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let highlighted = isEnabled && (isHovered || configuration.isPressed)
            configuration.label
                .foregroundStyle(highlighted ? Color.white : (isEnabled ? Color.primary : Color.secondary))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(highlighted ? Color.accentColor : Color.clear)
                )
                .onHover { isHovered = $0 }
        }
    }
}
