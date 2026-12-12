// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Loads and saves the device list as JSON.
public struct DeviceRepository: Sendable {
    public static let currentVersion = 1

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `~/Library/Application Support/WakeOnMac/devices.json`.
    public static func defaultFileURL(fileManager: FileManager = .default) throws -> URL {
        try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                            appropriateFor: nil, create: false)
            .appendingPathComponent("WakeOnMac", isDirectory: true)
            .appendingPathComponent("devices.json", isDirectory: false)
    }

    /// Returns an empty list when the file does not exist yet.
    public func load() throws -> [Device] {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        let file = try JSONDecoder().decode(StoredFile.self, from: data)
        guard file.version <= Self.currentVersion else {
            throw RepositoryError.unsupportedVersion(file.version)
        }
        return file.devices
    }

    /// Writes atomically, creating the folder if needed.
    public func save(_ devices: [Device]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(StoredFile(version: Self.currentVersion, devices: devices))
        try data.write(to: fileURL, options: .atomic)
    }

    public enum RepositoryError: Error, Equatable {
        case unsupportedVersion(Int)
    }

    private struct StoredFile: Codable {
        var version: Int
        var devices: [Device]
    }
}
