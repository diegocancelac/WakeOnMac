// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The editable text of a device form, validated when saving.
public struct DeviceDraft: Hashable, Sendable {
    public var name: String
    public var mac: String
    public var ip: String
    public var broadcast: String
    public var wakePort: String
    public var statusPort: String

    public init(name: String = "",
                mac: String = "",
                ip: String = "",
                broadcast: String = "",
                wakePort: String = String(Device.defaultWakePort),
                statusPort: String = "") {
        self.name = name
        self.mac = mac
        self.ip = ip
        self.broadcast = broadcast
        self.wakePort = wakePort
        self.statusPort = statusPort
    }

    public init(_ device: Device) {
        self.init(name: device.name,
                  mac: device.mac.description,
                  ip: device.ip?.description ?? "",
                  broadcast: device.broadcast.description,
                  wakePort: String(device.wakePort),
                  statusPort: device.statusPort.map(String.init) ?? "")
    }

    /// Every problem in the draft, in form order. Empty when it can be saved.
    public func validationErrors() -> [DeviceValidationError] {
        switch validate() {
        case .success: return []
        case .failure(let failure): return failure.errors
        }
    }

    /// Builds the device, keeping `id` when editing an existing one.
    /// An empty broadcast field means `255.255.255.255`.
    public func validate(id: UUID = UUID()) -> Result<Device, DeviceValidationFailure> {
        var errors: [DeviceValidationError] = []

        let name = trimmed(self.name)
        if name.isEmpty { errors.append(.emptyName) }

        var mac: MACAddress?
        do {
            mac = try MACAddress(parsing: self.mac)
        } catch let error as MACAddress.ParseError {
            errors.append(.invalidMAC(error))
        } catch {
            errors.append(.invalidMAC(.invalidFormat))
        }

        var ip: IPv4Address?
        if !trimmed(self.ip).isEmpty {
            ip = Self.hostAddress(self.ip)
            if ip == nil { errors.append(.invalidIP) }
        }

        var broadcast = IPv4Address.limitedBroadcast
        if !trimmed(self.broadcast).isEmpty {
            if let parsed = IPv4Address(self.broadcast), !parsed.isUnspecified {
                broadcast = parsed
            } else {
                errors.append(.invalidBroadcast)
            }
        }
        if let ip, ip == broadcast { errors.append(.broadcastIsDeviceIP) }

        let wakePort = Self.port(self.wakePort)
        if wakePort == nil { errors.append(.invalidWakePort) }

        var statusPort: UInt16?
        if !trimmed(self.statusPort).isEmpty {
            statusPort = Self.port(self.statusPort)
            if statusPort == nil { errors.append(.invalidStatusPort) }
        }

        guard errors.isEmpty, let mac, let wakePort else {
            return .failure(DeviceValidationFailure(errors: errors))
        }
        return .success(Device(id: id, name: name, mac: mac, ip: ip,
                               broadcast: broadcast, wakePort: wakePort, statusPort: statusPort))
    }

    private func trimmed(_ string: String) -> String {
        string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func hostAddress(_ string: String) -> IPv4Address? {
        guard let address = IPv4Address(string),
              !address.isUnspecified, !address.isMulticast,
              address != .limitedBroadcast else { return nil }
        return address
    }

    private static func port(_ string: String) -> UInt16? {
        let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let port = UInt16(text), port > 0 else { return nil }
        return port
    }
}

public enum DeviceValidationError: Error, Hashable, Sendable {
    case emptyName
    case invalidMAC(MACAddress.ParseError)
    case invalidIP
    case invalidBroadcast
    /// The magic packet must go to a broadcast address, not to the device.
    case broadcastIsDeviceIP
    case invalidWakePort
    case invalidStatusPort
}

public struct DeviceValidationFailure: Error, Hashable, Sendable {
    public let errors: [DeviceValidationError]
}
