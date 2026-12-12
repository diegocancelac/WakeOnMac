// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A computer that can be woken up.
///
/// `ip` is only used to check whether the device is on; the magic packet is
/// always sent to `broadcast`, never to `ip`, because a sleeping device does
/// not answer ARP and a packet addressed to it would not leave this Mac.
public struct Device: Identifiable, Hashable, Codable, Sendable {
    public static let defaultWakePort: UInt16 = 9

    public var id: UUID
    public var name: String
    public var mac: MACAddress
    /// Address used for the status check. `nil` means the status is unknown.
    public var ip: IPv4Address?
    /// Destination of the magic packet.
    public var broadcast: IPv4Address
    /// UDP port of the magic packet.
    public var wakePort: UInt16
    /// TCP port tried when the device does not answer ping (for example 3389
    /// on Windows, which blocks ping by default).
    public var statusPort: UInt16?

    public init(id: UUID = UUID(),
                name: String,
                mac: MACAddress,
                ip: IPv4Address? = nil,
                broadcast: IPv4Address = .limitedBroadcast,
                wakePort: UInt16 = Device.defaultWakePort,
                statusPort: UInt16? = nil) {
        self.id = id
        self.name = name
        self.mac = mac
        self.ip = ip
        self.broadcast = broadcast
        self.wakePort = wakePort
        self.statusPort = statusPort
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, mac, ip, broadcast, wakePort, statusPort
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        mac = try container.decode(MACAddress.self, forKey: .mac)
        ip = try container.decodeIfPresent(IPv4Address.self, forKey: .ip)
        broadcast = try container.decodeIfPresent(IPv4Address.self, forKey: .broadcast) ?? .limitedBroadcast
        wakePort = try container.decodeIfPresent(UInt16.self, forKey: .wakePort) ?? Self.defaultWakePort
        statusPort = try container.decodeIfPresent(UInt16.self, forKey: .statusPort)
    }
}
