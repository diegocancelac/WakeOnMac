// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WakeCore

/// The window shown from the menu bar icon.
struct PanelView: View {
    @EnvironmentObject private var model: AppModel

    /// Above this many devices the list scrolls instead of growing.
    private let maxVisibleRows = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let failure = model.loadFailure {
                LoadFailureView(failure: failure)
                Divider().padding(.vertical, 4)
            }

            deviceList

            if let notice = model.notice {
                NoticeView(notice: notice)
            }

            Divider().padding(.vertical, 4)

            MenuRowButton("Add Device…") { model.showEditor() }
                .disabled(model.isReadOnly)
            MenuRowButton("Discover Devices…") { model.showDiscovery() }
            MenuRowButton("Refresh Status", shortcut: "R", isBusy: model.isRefreshing) {
                model.refreshStatus()
            }
            .keyboardShortcut("r")
            .disabled(!model.devices.contains { $0.ip != nil })

            Divider().padding(.vertical, 4)

            OpenAtLoginRow(loginItem: model.loginItem)

            Divider().padding(.vertical, 4)

            MenuRowButton("Quit WakeOnMac", shortcut: "Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(6)
        .frame(width: 300)
        .background(PanelOpenObserver { model.panelOpened() })
    }

    @ViewBuilder
    private var deviceList: some View {
        if model.devices.isEmpty {
            if model.loadFailure == nil {
                Text("No devices yet. Add one to wake it from here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 10)
            }
        } else if model.devices.count > maxVisibleRows {
            ScrollView {
                rows
            }
            .frame(height: CGFloat(maxVisibleRows) * 40)
        } else {
            rows
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.devices) { device in
                DeviceRow(device: device)
            }
        }
    }
}

private struct LoadFailureView: View {
    @EnvironmentObject private var model: AppModel
    let failure: DeviceRepository.RepositoryError

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(message)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
            }
            .font(.callout)

            Text("WakeOnMac will not change the file until it can be read.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Show in Finder") { model.revealFileInFinder() }
                Button("Try Again") { model.reload() }
            }
            .controlSize(.small)
        }
        .padding(8)
    }

    private var message: LocalizedStringKey {
        switch failure {
        case .unsupportedVersion:
            return "The device list was saved by a newer version of WakeOnMac."
        case .corrupted:
            return "The device list file is damaged and could not be read."
        case .unreadable:
            return "The device list file could not be opened."
        }
    }
}

private struct NoticeView: View {
    @EnvironmentObject private var model: AppModel
    let notice: AppModel.Notice

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(notice.isError ? Color.yellow : Color.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.text)
                    .fixedSize(horizontal: false, vertical: true)
                if notice.showsLocalNetworkHelp {
                    Button("Open Local Network Settings…") { model.openLocalNetworkSettings() }
                        .controlSize(.small)
                }
            }
            Spacer(minLength: 0)
            if notice.isError {
                Button {
                    model.dismissNotice()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Dismiss")
            }
        }
        .font(.callout)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .transition(.opacity)
    }
}

private struct OpenAtLoginRow: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var loginItem: LoginItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(get: { loginItem.isEnabled || loginItem.needsApproval },
                                 set: { model.setOpenAtLogin($0) })) {
                Text("Open at Login")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .disabled(!loginItem.isAvailable)

            if loginItem.needsApproval {
                Button("Allow in System Settings…") { loginItem.openSystemSettings() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }
}
