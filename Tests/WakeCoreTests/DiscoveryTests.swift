// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class ARPTableParserTests: XCTestCase {
    func testParsesArpOutputAndNormalizesMAC() {
        let output = """
        ? (192.168.1.1) at a4:2b:b0:12:34:56 on en0 ifscope [ethernet]
        ? (192.168.1.20) at 0:1a:2b:3:4:5e on en0 ifscope [ethernet]
        ? (192.168.1.33) at (incomplete) on en0 ifscope [ethernet]
        ? (192.168.1.255) at ff:ff:ff:ff:ff:ff on en0 ifscope [ethernet]
        ? (224.0.0.251) at 1:0:5e:0:0:fb on en0 ifscope permanent [ethernet]
        router.home (10.0.0.1) at 2:0:0:0:0:1 on en7 [ethernet]
        garbage line
        """
        XCTAssertEqual(ARPTableParser.parse(arpOutput: output), [
            ARPEntry(ip: IPv4Address(192, 168, 1, 1), mac: MACAddress("A4:2B:B0:12:34:56")!, interface: "en0"),
            ARPEntry(ip: IPv4Address(192, 168, 1, 20), mac: MACAddress("00:1A:2B:03:04:5E")!, interface: "en0"),
            ARPEntry(ip: IPv4Address(10, 0, 0, 1), mac: MACAddress("02:00:00:00:00:01")!, interface: "en7"),
        ])
        XCTAssertEqual(ARPTableParser.parse(arpOutput: ""), [])
    }

    /// Builds one routing message as the kernel lays it out.
    private func message(headerSize: Int, ip: [UInt8], interface: String, mac: [UInt8]) -> [UInt8] {
        var inet = [UInt8](repeating: 0, count: 16)
        inet[0] = 16; inet[1] = 2  // sin_len, AF_INET
        inet.replaceSubrange(4..<8, with: ip)

        let name = Array(interface.utf8)
        var link: [UInt8] = [0, 18, 4, 0, 6, UInt8(name.count), UInt8(mac.count), 0] + name + mac
        link[0] = UInt8(max(link.count, 20))  // sdl_len, at least sizeof(sockaddr_dl)
        while link.count < Int(link[0]) { link.append(0) }
        while link.count % 4 != 0 { link.append(0) }

        var header = [UInt8](repeating: 0xEE, count: headerSize)
        let length = headerSize + inet.count + link.count
        header[0] = UInt8(length & 0xFF); header[1] = UInt8(length >> 8)
        return header + inet + link
    }

    func testParsesRoutingMessages() {
        let headerSize = 92
        let bytes = message(headerSize: headerSize, ip: [192, 168, 1, 20], interface: "en0",
                            mac: [0x00, 0x1A, 0x2B, 0x3C, 0x4D, 0x5E])
            + message(headerSize: headerSize, ip: [192, 168, 1, 21], interface: "en0", mac: [])  // incomplete
            + message(headerSize: headerSize, ip: [192, 168, 1, 255], interface: "en0", mac: [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
            + message(headerSize: headerSize, ip: [10, 0, 0, 7], interface: "bridge100",
                      mac: [0x02, 0x11, 0x22, 0x33, 0x44, 0x55])
        XCTAssertEqual(ARPTableParser.parse(routingMessages: bytes, headerSize: headerSize), [
            ARPEntry(ip: IPv4Address(192, 168, 1, 20), mac: MACAddress("00:1A:2B:3C:4D:5E")!, interface: "en0"),
            ARPEntry(ip: IPv4Address(10, 0, 0, 7), mac: MACAddress("02:11:22:33:44:55")!, interface: "bridge100"),
        ])
    }

    func testStopsAtTruncatedOrEmptyMessages() {
        let full = message(headerSize: 92, ip: [192, 168, 1, 20], interface: "en0",
                           mac: [0x00, 0x1A, 0x2B, 0x3C, 0x4D, 0x5E])
        XCTAssertEqual(ARPTableParser.parse(routingMessages: Array(full.dropLast(4)), headerSize: 92), [])
        XCTAssertEqual(ARPTableParser.parse(routingMessages: [0, 0, 1, 2], headerSize: 92), [])
        XCTAssertEqual(ARPTableParser.parse(routingMessages: [], headerSize: 92), [])
    }
}

final class DiscoveryTests: XCTestCase {
    private let lan = IPv4Subnet(address: IPv4Address(192, 168, 1, 37), prefixLength: 24)!
    private let mac = MACAddress("00:1A:2B:3C:4D:5E")!

    func testMergesPingAndARPAndFiltersAddresses() {
        let result = Discovery.merge(
            pingAnswered: [IPv4Address(192, 168, 1, 50), IPv4Address(192, 168, 1, 37), IPv4Address(8, 8, 8, 8)],
            arpEntries: [
                ARPEntry(ip: IPv4Address(192, 168, 1, 20), mac: mac),  // ignores ping
                ARPEntry(ip: IPv4Address(10, 0, 0, 7), mac: mac),      // other network
                ARPEntry(ip: IPv4Address(192, 168, 1, 0), mac: mac),   // network address
            ],
            subnets: [lan],
            ownAddresses: [IPv4Address(192, 168, 1, 37)],
            hostnames: [IPv4Address(192, 168, 1, 20): "nas.local."])
        XCTAssertEqual(result.map(\.ip), [IPv4Address(192, 168, 1, 20), IPv4Address(192, 168, 1, 50)])
        XCTAssertEqual(result[0].mac, mac)
        XCTAssertEqual(result[0].displayName, "nas")
        XCTAssertNil(result[1].mac, "answered ping, not in the ARP table")
        XCTAssertNil(result[1].displayName)
    }

    func testDraftIsPrefilledForTheEditor() throws {
        let device = DiscoveredDevice(ip: IPv4Address(192, 168, 1, 20), mac: mac, hostname: "Office-PC.local", subnet: lan)
        let saved = try device.draft.validate().get()
        XCTAssertEqual(saved.name, "Office-PC")
        XCTAssertEqual(saved.mac, mac)
        XCTAssertEqual(saved.ip, IPv4Address(192, 168, 1, 20))
        XCTAssertEqual(saved.broadcast, IPv4Address(192, 168, 1, 255))
        XCTAssertEqual(saved.wakePort, 9)
    }

    func testSweepTargetsOwnSlash24WithoutSelfOrDuplicates() {
        let wide = IPv4Subnet(address: IPv4Address(10, 1, 2, 3), prefixLength: 16)!
        let targets = Discovery.sweepTargets(subnets: [lan, wide, lan])
        XCTAssertEqual(targets.count, 253 + 253)
        XCTAssertFalse(targets.contains(IPv4Address(192, 168, 1, 37)))
        XCTAssertFalse(targets.contains(IPv4Address(10, 1, 2, 3)))
        XCTAssertTrue(targets.contains(IPv4Address(10, 1, 2, 254)))
        XCTAssertFalse(targets.contains(IPv4Address(10, 1, 3, 1)), "only the own /24 of a larger subnet")
        XCTAssertEqual(Discovery.sweepTargets(subnets: [lan], limit: 10).count, 10)
    }
}
