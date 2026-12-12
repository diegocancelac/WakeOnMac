// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class ICMPEchoTests: XCTestCase {
    func testChecksumMatchesRFC1071Example() {
        // RFC 1071, section 3: the sum of these words is 0xDDF2.
        XCTAssertEqual(ICMPEcho.checksum([0x00, 0x01, 0xF2, 0x03, 0xF4, 0xF5, 0xF6, 0xF7]), ~UInt16(0xDDF2))
    }

    func testChecksumPadsOddLength() {
        XCTAssertEqual(ICMPEcho.checksum([0xAB]), ~UInt16(0xAB00))
        XCTAssertEqual(ICMPEcho.checksum([]), 0xFFFF)
    }

    func testRequestLayout() {
        let packet = ICMPEcho.request(identifier: 0x1234, sequence: 0x0102, payload: [0xAA, 0xBB])
        XCTAssertEqual(packet.count, 10)
        XCTAssertEqual(packet[0], 8)
        XCTAssertEqual(packet[1], 0)
        XCTAssertEqual(Array(packet[4...7]), [0x12, 0x34, 0x01, 0x02])
        XCTAssertEqual(Array(packet[8...]), [0xAA, 0xBB])
        XCTAssertEqual(ICMPEcho.checksum(packet), 0, "a packet with a valid checksum sums to zero")
    }

    private func reply(identifier: UInt16, sequence: UInt16) -> [UInt8] {
        var packet = ICMPEcho.request(identifier: identifier, sequence: sequence, payload: [1, 2, 3])
        packet[0] = ICMPEcho.replyType
        packet[2] = 0; packet[3] = 0
        let sum = ICMPEcho.checksum(packet)
        packet[2] = UInt8(sum >> 8); packet[3] = UInt8(sum & 0xFF)
        return packet
    }

    func testParsesReplyWithoutIPHeader() {
        XCTAssertEqual(ICMPEcho.parseReply(reply(identifier: 7, sequence: 9)),
                       ICMPEcho.Reply(identifier: 7, sequence: 9))
    }

    func testParsesReplyAfterIPv4Header() {
        var ipHeader = [UInt8](repeating: 0, count: 20)
        ipHeader[0] = 0x45  // version 4, header length 5 words
        XCTAssertEqual(ICMPEcho.parseReply(ipHeader + reply(identifier: 0xBEEF, sequence: 1)),
                       ICMPEcho.Reply(identifier: 0xBEEF, sequence: 1))

        var withOptions = [UInt8](repeating: 0, count: 24)
        withOptions[0] = 0x46
        XCTAssertNotNil(ICMPEcho.parseReply(withOptions + reply(identifier: 1, sequence: 1)))
    }

    func testRejectsRequestsCorruptionAndShortInput() {
        XCTAssertNil(ICMPEcho.parseReply(ICMPEcho.request(identifier: 1, sequence: 1)), "echo request")
        var corrupted = reply(identifier: 1, sequence: 1)
        corrupted[8] ^= 0xFF
        XCTAssertNil(ICMPEcho.parseReply(corrupted), "bad checksum")
        XCTAssertNil(ICMPEcho.parseReply([0, 0, 0]))
        XCTAssertNil(ICMPEcho.parseReply([0x45] + [UInt8](repeating: 0, count: 22)), "truncated after IP header")
    }
}

final class StatusRoundTests: XCTestCase {
    private let mac = MACAddress("02:11:22:33:44:55")!
    private lazy var windows = Device(name: "Windows", mac: mac, ip: IPv4Address(192, 168, 1, 10), statusPort: 3389)
    private lazy var linux = Device(name: "Linux", mac: mac, ip: IPv4Address(192, 168, 1, 11))
    private lazy var noIP = Device(name: "No IP", mac: mac)
    private lazy var sameIP = Device(name: "Same IP", mac: mac, ip: IPv4Address(192, 168, 1, 10), statusPort: 3389)

    func testPingTargetsSkipDevicesWithoutIPAndDuplicates() {
        XCTAssertEqual(StatusRound.pingTargets(for: [windows, noIP, linux, sameIP]),
                       [IPv4Address(192, 168, 1, 10), IPv4Address(192, 168, 1, 11)])
    }

    func testTCPIsOnlyTriedWhenPingFailsAndAPortIsSet() {
        let endpoint = TCPEndpoint(address: IPv4Address(192, 168, 1, 10), port: 3389)
        XCTAssertEqual(StatusRound.tcpTargets(for: [windows, linux, noIP, sameIP], pingAnswered: []), [endpoint])
        XCTAssertEqual(StatusRound.tcpTargets(for: [windows], pingAnswered: [IPv4Address(192, 168, 1, 10)]), [])
    }

    func testStatuses() {
        let endpoint = TCPEndpoint(address: IPv4Address(192, 168, 1, 10), port: 3389)
        var result = StatusRound.statuses(for: [windows, linux, noIP], pingAnswered: [], tcpAnswered: [])
        XCTAssertEqual(result[windows.id], .offline)
        XCTAssertEqual(result[linux.id], .offline)
        XCTAssertEqual(result[noIP.id], .unknown)

        result = StatusRound.statuses(for: [windows, linux], pingAnswered: [IPv4Address(192, 168, 1, 11)],
                                      tcpAnswered: [endpoint])
        XCTAssertEqual(result[windows.id], .online, "answered on the TCP port")
        XCTAssertEqual(result[linux.id], .online, "answered ping")
    }
}
