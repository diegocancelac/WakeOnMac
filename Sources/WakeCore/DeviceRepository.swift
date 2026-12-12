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

    /// Returns an empty list when the file does not exist yet. Any other
    /// problem is reported as a `RepositoryError`, never as an empty list,
    /// so that callers do not overwrite a file they could not read.
    public func load() throws -> [Device] {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        } catch {
            throw RepositoryError.unreadable(String(describing: error))
        }
        let version: Int
        do {
            version = try JSONDecoder().decode(VersionHeader.self, from: data).version
        } catch {
            throw RepositoryError.corrupted(String(describing: error))
        }
        guard version <= Self.currentVersion else {
            throw RepositoryError.unsupportedVersion(version)
        }
        do {
            return try JSONDecoder().decode(StoredFile.self, from: data).devices
        } catch {
            throw RepositoryError.corrupted(String(describing: error))
        }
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

    public enum RepositoryError: Error, Equatable, Sendable {
        /// The file exists but could not be read (for example, permissions).
        case unreadable(String)
        /// The file is not valid JSON or does not describe valid devices.
        case corrupted(String)
        /// The file was written by a newer version of the app.
        case unsupportedVersion(Int)
    }

    private struct VersionHeader: Decodable {
        var version: Int
    }

    private struct StoredFile: Codable {
        var version: Int
        var devices: [Device]
    }
}
