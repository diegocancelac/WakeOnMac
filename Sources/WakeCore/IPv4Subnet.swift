// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// An IPv4 interface address together with its network mask.
public struct IPv4Subnet: Hashable, Sendable {
    public let address: IPv4Address
    public let prefixLength: Int

    public init?(address: IPv4Address, prefixLength: Int) {
        guard (0...32).contains(prefixLength) else { return nil }
        self.address = address
        self.prefixLength = prefixLength
    }

    /// Accepts only contiguous masks such as `255.255.255.0`.
    public init?(address: IPv4Address, netmask: IPv4Address) {
        let ones = netmask.value.nonzeroBitCount
        guard netmask.value == Self.maskValue(prefixLength: ones) else { return nil }
        self.init(address: address, prefixLength: ones)
    }

    public var netmask: IPv4Address { IPv4Address(value: Self.maskValue(prefixLength: prefixLength)) }
    public var network: IPv4Address { IPv4Address(value: address.value & netmask.value) }
    public var broadcast: IPv4Address { IPv4Address(value: address.value | ~netmask.value) }

    public func contains(_ other: IPv4Address) -> Bool {
        other.value & netmask.value == network.value
    }

    /// Usable host addresses, without the network and broadcast addresses
    /// (except in /31 and /32, which have none), at most `limit` of them.
    public func hosts(limit: Int = 1024) -> [IPv4Address] {
        let first: UInt32, last: UInt32
        switch prefixLength {
        case 32:
            first = address.value; last = address.value
        case 31:
            first = network.value; last = broadcast.value
        default:
            first = network.value + 1; last = broadcast.value - 1
        }
        let count = min(Int(last - first) + 1, max(limit, 0))
        return (0..<count).map { IPv4Address(value: first + UInt32($0)) }
    }

    /// The range to sweep when discovering devices: the subnet itself, or
    /// the /24 around `address` when the subnet is larger than that.
    public var sweepSubnet: IPv4Subnet {
        prefixLength >= 24 ? self : IPv4Subnet(address: address, prefixLength: 24)!
    }

    /// The broadcast address to wake a device at `ip`: the broadcast of the
    /// first local subnet that contains it, otherwise `255.255.255.255`.
    public static func suggestedBroadcast(for ip: IPv4Address?, localSubnets: [IPv4Subnet]) -> IPv4Address {
        guard let ip, let subnet = localSubnets.first(where: { $0.prefixLength < 31 && $0.contains(ip) }) else {
            return .limitedBroadcast
        }
        return subnet.broadcast
    }

    private static func maskValue(prefixLength: Int) -> UInt32 {
        prefixLength == 0 ? 0 : UInt32.max << (32 - prefixLength)
    }
}

extension IPv4Subnet: CustomStringConvertible {
    public var description: String { "\(network)/\(prefixLength)" }
}
