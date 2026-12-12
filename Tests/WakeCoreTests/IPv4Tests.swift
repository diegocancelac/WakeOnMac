// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class IPv4AddressTests: XCTestCase {
    func testParsesAndFormatsDottedQuad() {
        XCTAssertEqual(IPv4Address("192.168.1.10"), IPv4Address(192, 168, 1, 10))
        XCTAssertEqual(IPv4Address(" 10.0.0.1 ")?.description, "10.0.0.1")
        XCTAssertEqual(IPv4Address("255.255.255.255"), .limitedBroadcast)
        XCTAssertEqual(IPv4Address("0.0.0.0")?.value, 0)
    }

    func testRejectsMalformedAddresses() {
        for input in ["", "1.2.3", "1.2.3.4.5", "256.1.1.1", "1.2.3.-4", "01.2.3.4",
                      "1..3.4", "a.b.c.d", "1.2.3.4 5", "١.2.3.4", "1.2.3.0x4"] {
            XCTAssertNil(IPv4Address(input), "input: \(input.debugDescription)")
        }
    }

    func testClassifiesSpecialAddresses() {
        XCTAssertTrue(IPv4Address(127, 0, 0, 1).isLoopback)
        XCTAssertTrue(IPv4Address(224, 0, 0, 251).isMulticast)
        XCTAssertTrue(IPv4Address(0, 0, 0, 0).isUnspecified)
        XCTAssertFalse(IPv4Address(192, 168, 1, 1).isMulticast)
    }

    func testCodableUsesString() throws {
        let data = try JSONEncoder().encode([IPv4Address(10, 0, 0, 5)])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"["10.0.0.5"]"#)
        XCTAssertThrowsError(try JSONDecoder().decode([IPv4Address].self, from: Data(#"["10.0.0"]"#.utf8)))
    }
}

final class IPv4SubnetTests: XCTestCase {
    func testComputesNetworkAndBroadcast() throws {
        let subnet = try XCTUnwrap(IPv4Subnet(address: IPv4Address(192, 168, 1, 37),
                                              netmask: IPv4Address(255, 255, 255, 0)))
        XCTAssertEqual(subnet.prefixLength, 24)
        XCTAssertEqual(subnet.network, IPv4Address(192, 168, 1, 0))
        XCTAssertEqual(subnet.broadcast, IPv4Address(192, 168, 1, 255))
        XCTAssertEqual(subnet.description, "192.168.1.0/24")
        XCTAssertTrue(subnet.contains(IPv4Address(192, 168, 1, 200)))
        XCTAssertFalse(subnet.contains(IPv4Address(192, 168, 2, 1)))
    }

    func testRejectsNonContiguousMask() {
        XCTAssertNil(IPv4Subnet(address: IPv4Address(10, 0, 0, 1), netmask: IPv4Address(255, 0, 255, 0)))
        XCTAssertNil(IPv4Subnet(address: IPv4Address(10, 0, 0, 1), prefixLength: 33))
    }

    func testHostsExcludeNetworkAndBroadcast() throws {
        let subnet = try XCTUnwrap(IPv4Subnet(address: IPv4Address(192, 168, 1, 37), prefixLength: 24))
        let hosts = subnet.hosts()
        XCTAssertEqual(hosts.count, 254)
        XCTAssertEqual(hosts.first, IPv4Address(192, 168, 1, 1))
        XCTAssertEqual(hosts.last, IPv4Address(192, 168, 1, 254))
        XCTAssertEqual(subnet.hosts(limit: 10).count, 10)
    }

    func testHostsOfPointToPointSubnets() throws {
        let p31 = try XCTUnwrap(IPv4Subnet(address: IPv4Address(10, 0, 0, 1), prefixLength: 31))
        XCTAssertEqual(p31.hosts(), [IPv4Address(10, 0, 0, 0), IPv4Address(10, 0, 0, 1)])
        let p32 = try XCTUnwrap(IPv4Subnet(address: IPv4Address(10, 0, 0, 1), prefixLength: 32))
        XCTAssertEqual(p32.hosts(), [IPv4Address(10, 0, 0, 1)])
    }

    func testSweepIsLimitedToOwnSlash24() throws {
        let large = try XCTUnwrap(IPv4Subnet(address: IPv4Address(10, 1, 2, 3), prefixLength: 16))
        XCTAssertEqual(large.sweepSubnet.description, "10.1.2.0/24")
        XCTAssertEqual(large.sweepSubnet.hosts().count, 254)
        let small = try XCTUnwrap(IPv4Subnet(address: IPv4Address(10, 1, 2, 3), prefixLength: 26))
        XCTAssertEqual(small.sweepSubnet, small)
    }

    func testSuggestedBroadcast() throws {
        let lan = try XCTUnwrap(IPv4Subnet(address: IPv4Address(192, 168, 1, 37), prefixLength: 24))
        let vpn = try XCTUnwrap(IPv4Subnet(address: IPv4Address(10, 8, 0, 2), prefixLength: 24))
        XCTAssertEqual(IPv4Subnet.suggestedBroadcast(for: IPv4Address(192, 168, 1, 50), localSubnets: [vpn, lan]),
                       IPv4Address(192, 168, 1, 255))
        XCTAssertEqual(IPv4Subnet.suggestedBroadcast(for: IPv4Address(172, 16, 0, 5), localSubnets: [lan]),
                       .limitedBroadcast)
        XCTAssertEqual(IPv4Subnet.suggestedBroadcast(for: nil, localSubnets: [lan]), .limitedBroadcast)
    }
}
