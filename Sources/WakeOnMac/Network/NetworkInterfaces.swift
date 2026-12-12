// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import WakeCore

enum NetworkInterfaces {
    /// IPv4 subnets of the interfaces that are up, excluding loopback and
    /// point-to-point links (VPN tunnels). Built-in Ethernet and Wi-Fi
    /// (`en*`) come first.
    static func localSubnets() -> [IPv4Subnet] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var found: [(name: String, subnet: IPv4Subnet)] = []
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0,
                  flags & IFF_LOOPBACK == 0, flags & IFF_POINTOPOINT == 0,
                  let address = entry.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
                  let netmask = entry.ifa_netmask,
                  let subnet = IPv4Subnet(address: ipv4(address), netmask: ipv4(netmask)) else { continue }
            found.append((String(cString: entry.ifa_name), subnet))
        }
        return found
            .sorted { ($0.name.hasPrefix("en") ? 0 : 1, $0.name) < ($1.name.hasPrefix("en") ? 0 : 1, $1.name) }
            .map(\.subnet)
    }

    private static func ipv4(_ address: UnsafeMutablePointer<sockaddr>) -> IPv4Address {
        address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
            IPv4Address(value: UInt32(bigEndian: $0.pointee.sin_addr.s_addr))
        }
    }
}
