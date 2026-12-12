// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The device list as the app edits it, backed by a `DeviceRepository`.
///
/// If the file exists but cannot be loaded (damaged, unreadable or written
/// by a newer version), the library becomes read-only: every change throws
/// `DeviceLibraryError.readOnly` and the file is never written, so the
/// user's data can still be recovered.
public struct DeviceLibrary: Sendable {
    public let repository: DeviceRepository
    public private(set) var devices: [Device] = []
    public private(set) var loadFailure: DeviceRepository.RepositoryError?

    public var isReadOnly: Bool { loadFailure != nil }

    public init(repository: DeviceRepository) {
        self.repository = repository
        reload()
    }

    /// Reads the file again, for example after the user repaired it.
    public mutating func reload() {
        do {
            devices = try repository.load()
            loadFailure = nil
        } catch let error as DeviceRepository.RepositoryError {
            devices = []
            loadFailure = error
        } catch {
            devices = []
            loadFailure = .unreadable(String(describing: error))
        }
    }

    /// Replaces the device with the same id, or appends it.
    public mutating func upsert(_ device: Device) throws {
        var updated = devices
        if let index = updated.firstIndex(where: { $0.id == device.id }) {
            updated[index] = device
        } else {
            updated.append(device)
        }
        try commit(updated)
    }

    public mutating func remove(id: Device.ID) throws {
        try commit(devices.filter { $0.id != id })
    }

    /// Saves first and only then updates memory, so a failed save leaves
    /// both in their previous state.
    private mutating func commit(_ updated: [Device]) throws {
        if let loadFailure { throw DeviceLibraryError.readOnly(loadFailure) }
        try repository.save(updated)
        devices = updated
    }
}

public enum DeviceLibraryError: Error, Equatable, Sendable {
    /// Changes are refused because the file on disk could not be loaded.
    case readOnly(DeviceRepository.RepositoryError)
}
