// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A host found while sweeping the local network.
public struct DiscoveredDevice: Identifiable, Hashable, Sendable {
    public let ip: IPv4Address
    /// `nil` when the host answered ping but its MAC address is not in the
    /// ARP table (for example, behind a router).
    public let mac: MACAddress?
    public let hostname: String?
    /// The subnet it was found on, for the broadcast address.
    public let subnet: IPv4Subnet

    public var id: IPv4Address { ip }

    public init(ip: IPv4Address, mac: MACAddress?, hostname: String?, subnet: IPv4Subnet) {
        self.ip = ip
        self.mac = mac
        self.hostname = hostname
        self.subnet = subnet
    }

    /// The host name without a trailing dot or `.local`, e.g. `nas` for `nas.local.`
    public var displayName: String? {
        guard var name = hostname?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        if name.hasSuffix(".") { name.removeLast() }
        if name.lowercased().hasSuffix(".local") { name.removeLast(6) }
        return name.isEmpty ? nil : name
    }

    /// A form prefilled to save this host as a device.
    public var draft: DeviceDraft {
        DeviceDraft(name: displayName ?? "",
                    mac: mac?.description ?? "",
                    ip: ip.description,
                    broadcast: subnet.prefixLength < 31 ? subnet.broadcast.description : "")
    }
}

public enum Discovery {
    /// Combines the hosts that answered ping with the ARP table (which also
    /// lists hosts that ignore ping, because the sweep made the Mac resolve
    /// their addresses). Keeps only addresses inside `subnets`, leaves out
    /// this Mac's own addresses and sorts by IP.
    public static func merge(pingAnswered: Set<IPv4Address>,
                             arpEntries: [ARPEntry],
                             subnets: [IPv4Subnet],
                             ownAddresses: Set<IPv4Address>,
                             hostnames: [IPv4Address: String] = [:]) -> [DiscoveredDevice] {
        func subnet(for ip: IPv4Address) -> IPv4Subnet? {
            guard !ownAddresses.contains(ip) else { return nil }
            return subnets.first { subnet in
                subnet.contains(ip) && ip != subnet.network && ip != subnet.broadcast
            }
        }

        var macs: [IPv4Address: MACAddress] = [:]
        for entry in arpEntries where macs[entry.ip] == nil {
            macs[entry.ip] = entry.mac
        }

        let addresses = pingAnswered.union(macs.keys)
        return addresses.compactMap { ip -> DiscoveredDevice? in
            guard let subnet = subnet(for: ip) else { return nil }
            return DiscoveredDevice(ip: ip, mac: macs[ip], hostname: hostnames[ip], subnet: subnet)
        }
        .sorted { $0.ip < $1.ip }
    }

    /// Hosts to sweep: the own /24 (or smaller subnet) of each interface,
    /// without duplicates, this Mac's addresses, or more than `limit` hosts.
    public static func sweepTargets(subnets: [IPv4Subnet], limit: Int = 1024) -> [IPv4Address] {
        let own = Set(subnets.map(\.address))
        var seen = Set<IPv4Address>()
        var targets: [IPv4Address] = []
        for subnet in subnets {
            for host in subnet.sweepSubnet.hosts(limit: limit) where !own.contains(host) {
                guard targets.count < limit else { return targets }
                if seen.insert(host).inserted { targets.append(host) }
            }
        }
        return targets
    }
}
