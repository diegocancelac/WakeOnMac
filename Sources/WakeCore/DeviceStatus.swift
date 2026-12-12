// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum DeviceStatus: Equatable, Sendable {
    /// The device has no IP address, so it cannot be checked.
    case unknown
    case online
    case offline
}

/// A TCP port on a host, tried when the host does not answer ping.
public struct TCPEndpoint: Hashable, Sendable {
    public let address: IPv4Address
    public let port: UInt16

    public init(address: IPv4Address, port: UInt16) {
        self.address = address
        self.port = port
    }
}

/// The decisions of one status check, separate from the networking: who
/// to ping, which TCP ports to try next, and the resulting status.
public enum StatusRound {
    /// Each IP address once, in device order.
    public static func pingTargets(for devices: [Device]) -> [IPv4Address] {
        var seen = Set<IPv4Address>()
        return devices.compactMap(\.ip).filter { seen.insert($0).inserted }
    }

    /// TCP ports of devices whose IP did not answer ping.
    public static func tcpTargets(for devices: [Device], pingAnswered: Set<IPv4Address>) -> [TCPEndpoint] {
        var seen = Set<TCPEndpoint>()
        return devices.compactMap { device -> TCPEndpoint? in
            guard let ip = device.ip, let port = device.statusPort, !pingAnswered.contains(ip) else { return nil }
            return TCPEndpoint(address: ip, port: port)
        }
        .filter { seen.insert($0).inserted }
    }

    public static func statuses(for devices: [Device], pingAnswered: Set<IPv4Address>,
                                tcpAnswered: Set<TCPEndpoint>) -> [Device.ID: DeviceStatus] {
        var result: [Device.ID: DeviceStatus] = [:]
        for device in devices {
            guard let ip = device.ip else {
                result[device.id] = .unknown
                continue
            }
            let answeredTCP = device.statusPort.map { tcpAnswered.contains(TCPEndpoint(address: ip, port: $0)) } ?? false
            result[device.id] = pingAnswered.contains(ip) || answeredTCP ? .online : .offline
        }
        return result
    }
}
