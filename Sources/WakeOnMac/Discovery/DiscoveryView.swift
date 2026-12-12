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

/// The two lines shown for a device found on the network.
struct DiscoveryRowLabels: Equatable {
    let title: String
    let subtitle: String

    init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    /// The saved name wins over the host name; without a name the IP is the
    /// title, and the subtitle does not repeat it.
    init(device: DiscoveredDevice, saved: Device?) {
        let mac = device.mac?.description ?? String(localized: "MAC address unknown")
        if let name = saved?.name ?? device.displayName {
            title = name
            subtitle = "\(device.ip)  ·  \(mac)"
        } else {
            title = device.ip.description
            subtitle = mac
        }
    }
}

extension DiscoveredDevice {
    /// The saved device with the same MAC address, or else the same IP.
    func savedMatch(in devices: [Device]) -> Device? {
        if let mac, let match = devices.first(where: { $0.mac == mac }) { return match }
        return devices.first { $0.ip == ip }
    }
}

private struct DiscoveryRow: View {
    let device: DiscoveredDevice
    @ObservedObject var model: AppModel

    var body: some View {
        let saved = device.savedMatch(in: model.devices)
        let labels = DiscoveryRowLabels(device: device, saved: saved)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: labels.title)
                    .lineLimit(1)
                Text(verbatim: labels.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if saved != nil {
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
