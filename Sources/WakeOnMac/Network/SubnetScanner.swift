// SPDX-License-Identifier: GPL-3.0-or-later

import WakeCore

struct ScanResult: Sendable {
    /// The local subnets that were searched; empty without a network.
    var subnets: [IPv4Subnet]
    var devices: [DiscoveredDevice]
}

protocol SubnetScanning: Sendable {
    func scan() async -> ScanResult
}

/// Finds the devices that are on: pings every host of the local subnets at
/// once, then reads the ARP table, which also lists hosts that ignore ping
/// because the sweep made this Mac resolve their addresses, and finally
/// asks for their names. Takes about `pingTimeout + nameTimeout` (2.5 s)
/// at most.
struct SubnetScanner: SubnetScanning {
    var pingTimeout: Duration = .milliseconds(1500)
    var nameTimeout: Duration = .seconds(1)

    func scan() async -> ScanResult {
        let subnets = NetworkInterfaces.localSubnets().filter { $0.prefixLength <= 30 }
        guard !subnets.isEmpty else { return ScanResult(subnets: [], devices: []) }

        let answered = await ICMPPinger.answering(Discovery.sweepTargets(subnets: subnets), timeout: pingTimeout)
        let arpEntries = await runBlocking { ARPTable.entries() }
        let own = Set(subnets.map(\.address))
        let found = Discovery.merge(pingAnswered: answered, arpEntries: arpEntries,
                                    subnets: subnets, ownAddresses: own)
        let names = await HostNames.lookup(found.map(\.ip), timeout: nameTimeout)
        let devices = Discovery.merge(pingAnswered: answered, arpEntries: arpEntries,
                                      subnets: subnets, ownAddresses: own, hostnames: names)
        return ScanResult(subnets: subnets, devices: devices)
    }
}
