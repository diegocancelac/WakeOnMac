// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WakeCore

struct DeviceRow: View {
    @EnvironmentObject private var model: AppModel
    let device: Device

    var body: some View {
        HStack(spacing: 8) {
            StatusIndicator(status: model.status(of: device))

            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Group {
                    if let ip = device.ip {
                        Text(verbatim: ip.description)
                    } else {
                        Text("No IP address, status unknown")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Button("Wake") { model.wake(device) }
                .controlSize(.small)
                .help(Text("Send a magic packet to \(device.broadcast.description)"))

            Menu {
                Button("Edit…") { model.showEditor(for: device) }
                Button("Delete…") {
                    // Let the menu close before the modal alert runs.
                    DispatchQueue.main.async { model.confirmDelete(device) }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .disabled(model.isReadOnly)
            .help("More")
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
    }
}

/// A dot in system colors: green when on, grey when off, an outline when
/// the status is unknown or has not been checked yet.
private struct StatusIndicator: View {
    let status: DeviceStatus?

    var body: some View {
        Group {
            switch status {
            case .online:
                Circle().fill(Color.green)
            case .offline:
                Circle().fill(Color.secondary.opacity(0.5))
            case .unknown, nil:
                Circle().strokeBorder(Color.secondary.opacity(0.6), lineWidth: 1)
            }
        }
        .frame(width: 8, height: 8)
        .help(label)
        .accessibilityLabel(label)
    }

    private var label: Text {
        switch status {
        case .online: return Text("On")
        case .offline: return Text("Off")
        case .unknown: return Text("Unknown")
        case nil: return Text("Not checked yet")
        }
    }
}
