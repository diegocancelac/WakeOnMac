// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WakeCore

/// Form to add a device or edit an existing one.
struct DeviceEditorView: View {
    @ObservedObject var model: AppModel
    private let deviceID: UUID?
    private let onClose: () -> Void

    @State private var draft: DeviceDraft
    /// Errors are shown after the first attempt to save.
    @State private var showsErrors = false
    @State private var saveError: String?
    /// The last broadcast address filled in automatically; while the field
    /// still holds it, changing the IP updates it.
    @State private var autoBroadcast: String

    init(model: AppModel, device: Device?, prefill: DeviceDraft?, onClose: @escaping () -> Void) {
        self.model = model
        deviceID = device?.id
        self.onClose = onClose
        let initial = device.map(DeviceDraft.init) ?? prefill ?? DeviceDraft()
        _draft = State(initialValue: initial)
        _autoBroadcast = State(initialValue: device == nil ? initial.broadcast : "")
    }

    private var errors: [DeviceValidationError] {
        showsErrors ? draft.validationErrors() : []
    }

    /// Width of the field column, so that long help and error texts wrap
    /// instead of widening the window.
    private let fieldWidth: CGFloat = 280

    // A Grid rather than a grouped Form: a grouped Form scrolls, so it has
    // no height of its own and an AppKit window sized from its content
    // collapses to the buttons.
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 10) {
                fieldRow("Name", text: $draft.name, prompt: Text("Office PC"), errors: [.emptyName])
                fieldRow("MAC address", text: $draft.mac, prompt: Text(verbatim: "AA:BB:CC:DD:EE:FF"),
                         errors: macErrors)
                fieldRow("IP address", text: $draft.ip, prompt: Text("Optional"), errors: [.invalidIP])
                footnote("Used to show whether the device is on and to fill in the broadcast address.")

                sectionHeader("Wake")
                fieldRow("Broadcast address", text: $draft.broadcast,
                         prompt: Text(verbatim: IPv4Address.limitedBroadcast.description),
                         errors: [.invalidBroadcast, .broadcastIsDeviceIP])
                fieldRow("Port", text: $draft.wakePort, prompt: Text(verbatim: String(Device.defaultWakePort)),
                         errors: [.invalidWakePort])
                footnote("The magic packet is sent to this broadcast address, never to the device’s IP address.")

                sectionHeader("Status")
                fieldRow("TCP port", text: $draft.statusPort, prompt: Text("Optional, for example 3389"),
                         errors: [.invalidStatusPort])
                footnote("Tried when the device does not answer ping. Windows blocks ping by default; port 3389 (Remote Desktop) usually answers.")
            }

            if let saveError {
                Text(saveError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onClose)
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .fixedSize()
        .onChange(of: draft.ip) { ip in
            suggestBroadcast(for: ip)
        }
    }

    private func fieldRow(_ label: LocalizedStringKey, text: Binding<String>, prompt: Text,
                          errors kinds: [DeviceValidationError]) -> some View {
        GridRow {
            Text(label)
                .gridColumnAlignment(.trailing)
            VStack(alignment: .leading, spacing: 4) {
                TextField(label, text: text, prompt: prompt)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                fieldErrors(kinds)
            }
            .frame(width: fieldWidth, alignment: .leading)
        }
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        GridRow {
            Text(title)
                .font(.headline)
                .gridCellColumns(2)
                .padding(.top, 8)
        }
    }

    private func footnote(_ text: LocalizedStringKey) -> some View {
        GridRow {
            Color.clear
                .gridCellUnsizedAxes([.horizontal, .vertical])
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: fieldWidth, alignment: .leading)
        }
    }

    private var macErrors: [DeviceValidationError] {
        [.invalidMAC(.invalidFormat), .invalidMAC(.allZeros), .invalidMAC(.broadcast), .invalidMAC(.multicast)]
    }

    @ViewBuilder
    private func fieldErrors(_ kinds: [DeviceValidationError]) -> some View {
        ForEach(errors.filter(kinds.contains), id: \.self) { error in
            Text(message(for: error))
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func message(for error: DeviceValidationError) -> LocalizedStringKey {
        switch error {
        case .emptyName:
            return "Enter a name."
        case .invalidMAC(.invalidFormat):
            return "Enter a MAC address such as AA:BB:CC:DD:EE:FF."
        case .invalidMAC(.allZeros), .invalidMAC(.broadcast):
            return "This MAC address does not belong to a network card."
        case .invalidMAC(.multicast):
            return "This is a multicast address. Enter the MAC address of the device’s network card."
        case .invalidIP:
            return "Enter an IPv4 address such as 192.168.1.20, or leave it empty."
        case .invalidBroadcast:
            return "Enter an IPv4 broadcast address such as 192.168.1.255."
        case .broadcastIsDeviceIP:
            return "The broadcast address must be different from the device’s IP address."
        case .invalidWakePort:
            return "Enter a port from 1 to 65535."
        case .invalidStatusPort:
            return "Enter a port from 1 to 65535, or leave it empty."
        }
    }

    private func suggestBroadcast(for ip: String) {
        guard draft.broadcast.trimmingCharacters(in: .whitespaces).isEmpty || draft.broadcast == autoBroadcast,
              let address = IPv4Address(ip) else { return }
        let suggestion = IPv4Subnet.suggestedBroadcast(for: address,
                                                       localSubnets: NetworkInterfaces.localSubnets())
        guard suggestion != .limitedBroadcast else { return }
        draft.broadcast = suggestion.description
        autoBroadcast = draft.broadcast
    }

    private func save() {
        showsErrors = true
        saveError = nil
        guard case .success(let device) = draft.validate(id: deviceID ?? UUID()) else { return }
        do {
            try model.save(device)
            onClose()
        } catch DeviceLibraryError.readOnly {
            saveError = String(localized: "Changes are disabled because the device list could not be read.")
        } catch {
            saveError = String(localized: "Could not save the device: \(error.localizedDescription)")
        }
    }
}
