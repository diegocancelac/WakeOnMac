// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import WakeCore

/// State shared by the panel and the windows. Everything here runs on the
/// main actor; nothing is scheduled while the panel is closed.
@MainActor
final class AppModel: ObservableObject {
    struct Notice: Equatable, Identifiable {
        let id = UUID()
        let text: String
        let isError: Bool
        /// Offer a shortcut to the Local Network privacy settings.
        let showsLocalNetworkHelp: Bool
    }

    @Published private(set) var devices: [Device] = []
    @Published private(set) var loadFailure: DeviceRepository.RepositoryError?
    @Published private(set) var notice: Notice?
    /// Last known status of each device. Kept between openings of the
    /// panel, so it shows at once while a new round runs.
    @Published private(set) var statuses: [Device.ID: DeviceStatus] = [:]
    @Published private(set) var isRefreshing = false

    let windows = WindowPresenter()
    let discovery: DiscoveryModel
    let loginItem = LoginItem()

    private var library: DeviceLibrary
    private let sender: any WakeSender
    private let statusChecker: any StatusChecking
    private var noticeTask: Task<Void, Never>?

    init(repository: DeviceRepository = DeviceRepository(fileURL: AppModel.defaultFileURL()),
         sender: any WakeSender = UDPWakeSender(),
         statusChecker: any StatusChecking = StatusChecker(),
         scanner: any SubnetScanning = SubnetScanner()) {
        discovery = DiscoveryModel(scanner: scanner)
        self.sender = sender
        self.statusChecker = statusChecker
        library = DeviceLibrary(repository: repository)
        publishLibrary()
    }

    var isReadOnly: Bool { library.isReadOnly }
    var fileURL: URL { library.repository.fileURL }

    // MARK: Devices

    func save(_ device: Device) throws {
        let previous = library.devices.first { $0.id == device.id }
        try library.upsert(device)
        if previous?.ip != device.ip || previous?.statusPort != device.statusPort {
            statuses[device.id] = nil
        }
        publishLibrary()
    }

    /// The status to show for `device`: `nil` while it has never been checked.
    func status(of device: Device) -> DeviceStatus? {
        device.ip == nil ? .unknown : statuses[device.id]
    }

    func delete(_ device: Device) {
        do {
            try library.remove(id: device.id)
        } catch {
            show(String(localized: "Could not delete “\(device.name)”."), isError: true)
        }
        publishLibrary()
    }

    func reload() {
        library.reload()
        publishLibrary()
    }

    func revealFileInFinder() {
        let url = fileURL
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    private func publishLibrary() {
        devices = library.devices
        loadFailure = library.loadFailure
        let ids = Set(devices.map(\.id))
        statuses = statuses.filter { ids.contains($0.key) }
    }

    // MARK: Status

    /// Starts a status round unless one is already running. Called each
    /// time the panel opens and from Refresh Status; never on a timer.
    @discardableResult
    func refreshStatus() -> Task<Void, Never>? {
        guard !isRefreshing else { return nil }
        let devices = self.devices
        guard devices.contains(where: { $0.ip != nil }) else { return nil }
        isRefreshing = true
        return Task { [weak self, statusChecker] in
            let result = await statusChecker.check(devices)
            guard let self else { return }
            // Devices edited or removed during the round keep their state.
            for device in devices {
                guard let current = self.devices.first(where: { $0.id == device.id }),
                      current.ip == device.ip, current.statusPort == device.statusPort else { continue }
                self.statuses[device.id] = result[device.id]
            }
            self.isRefreshing = false
        }
    }

    // MARK: Wake

    func wake(_ device: Device) {
        Task {
            do {
                try await sender.wake(device)
                show(String(localized: "Packet sent to \(device.name)"), isError: false)
            } catch let error as WakeError where error.mayBeLocalNetworkDenied {
                show(String(localized: "Could not send the packet to \(device.name). WakeOnMac may not have Local Network access."),
                     isError: true, showsLocalNetworkHelp: true)
            } catch {
                show(String(localized: "Could not send the packet to \(device.name)."), isError: true)
            }
        }
    }

    // MARK: Notices

    func show(_ text: String, isError: Bool, showsLocalNetworkHelp: Bool = false) {
        let notice = Notice(text: text, isError: isError, showsLocalNetworkHelp: showsLocalNetworkHelp)
        self.notice = notice
        noticeTask?.cancel()
        // Errors stay until dismissed or replaced; confirmations fade out.
        guard !isError else { return }
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, self?.notice?.id == notice.id else { return }
            self?.notice = nil
        }
    }

    func dismissNotice() {
        noticeTask?.cancel()
        notice = nil
    }

    func openLocalNetworkSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocalNetwork")!
        NSWorkspace.shared.open(url)
    }

    // MARK: Panel

    /// Called each time the panel opens.
    func panelOpened() {
        loginItem.refresh()
        refreshStatus()
    }

    func setOpenAtLogin(_ enabled: Bool) {
        do {
            try loginItem.setEnabled(enabled)
        } catch {
            show(String(localized: "Could not change Open at Login: \(error.localizedDescription)"), isError: true)
        }
    }

    // MARK: Windows

    func showEditor(for device: Device? = nil, prefill: DeviceDraft? = nil) {
        guard !isReadOnly else { return }
        let title = device == nil ? String(localized: "Add Device") : String(localized: "Edit Device")
        windows.show(id: .editor, title: title) {
            DeviceEditorView(model: self, device: device, prefill: prefill) { [weak self] in
                self?.windows.close(id: .editor)
            }
        }
    }

    /// Opens the Discover Devices window and starts a new search.
    func showDiscovery() {
        windows.show(id: .discovery, title: String(localized: "Discover Devices")) {
            DiscoveryView(discovery: discovery, model: self) { [weak self] in
                self?.windows.close(id: .discovery)
            }
        }
        discovery.scan()
    }

    func confirmDelete(_ device: Device) {
        guard !isReadOnly else { return }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Delete “\(device.name)”?")
        alert.informativeText = String(localized: "The device is removed from WakeOnMac. This cannot be undone.")
        let deleteButton = alert.addButton(withTitle: String(localized: "Delete"))
        deleteButton.hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            delete(device)
        }
    }

    // MARK: Storage location

    nonisolated static func defaultFileURL() -> URL {
        if let url = try? DeviceRepository.defaultFileURL() { return url }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/WakeOnMac/devices.json")
    }
}
