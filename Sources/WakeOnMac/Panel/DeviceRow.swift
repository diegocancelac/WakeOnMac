// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WakeCore

struct DeviceRow: View {
    @EnvironmentObject private var model: AppModel
    let device: Device

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Group {
                    if let ip = device.ip {
                        Text(verbatim: ip.description)
                    } else {
                        Text("No IP address")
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
