// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WakeCore

struct DiscoveryView: View {
    @ObservedObject var discovery: DiscoveryModel
    @ObservedObject var model: AppModel
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            // A fixed height: the list scrolls, so it has no height of its
            // own and the window is sized from its content.
            List(discovery.devices) { device in
                DiscoveryRow(device: device, model: model)
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            .frame(height: 280)
            .overlay {
                if discovery.hasScanned, !discovery.isScanning, discovery.devices.isEmpty {
                    Group {
                        if discovery.subnets.isEmpty {
                            Text("Not connected to a local network.")
                        } else {
                            Text("No devices found.")
                        }
                    }
                    .foregroundStyle(.secondary)
                }
            }

            Text("Devices that are off do not appear. Turn a device on and search again, or add it by hand.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Add by Hand…") { model.showEditor() }
                    .disabled(model.isReadOnly)
                Spacer()
                Button("Search Again") { discovery.scan() }
                    .disabled(discovery.isScanning)
                Button("Done", action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .fixedSize()
    }

    private var subnetList: String {
        discovery.subnets.map(\.sweepSubnet.description).joined(separator: ", ")
    }

    @ViewBuilder
    private var header: some View {
        HStack(spacing: 8) {
            if discovery.isScanning {
                ProgressView()
                    .controlSize(.small)
                if discovery.subnets.isEmpty {
                    Text("Searching the local network…")
                } else {
                    Text("Searching \(subnetList)…")
                }
            } else if discovery.subnets.isEmpty {
                Text("Devices on the local network")
            } else {
                Text("Devices that answered on \(subnetList)")
            }
        }
        .font(.headline)
        .frame(height: 20)
    }
}

private struct DiscoveryRow: View {
    let device: DiscoveredDevice
    @ObservedObject var model: AppModel

    private var isSaved: Bool {
        model.devices.contains { saved in
            if let mac = device.mac, saved.mac == mac { return true }
            return saved.ip == device.ip
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: device.displayName ?? device.ip.description)
                    .lineLimit(1)
                Group {
                    if let mac = device.mac {
                        Text(verbatim: "\(device.ip)  ·  \(mac)")
                    } else {
                        Text("\(device.ip.description)  ·  MAC address unknown")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            if isSaved {
                Text("Added")
                    .foregroundStyle(.secondary)
            } else {
                Button("Add…") { model.showEditor(prefill: device.draft) }
                    .disabled(device.mac == nil || model.isReadOnly)
                    .help(device.mac == nil ? Text("The MAC address is needed to wake the device.") : Text("Add this device"))
            }
        }
        .padding(.vertical, 3)
    }
}
