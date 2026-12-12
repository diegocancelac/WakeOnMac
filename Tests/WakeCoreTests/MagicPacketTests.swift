// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class MagicPacketTests: XCTestCase {
    func testPacketIs102Bytes() throws {
        let address = try XCTUnwrap(MACAddress("00:1A:2B:3C:4D:5E"))
        XCTAssertEqual(MagicPacket.length, 102)
        XCTAssertEqual(MagicPacket.make(for: address).count, 102)
    }

    func testPacketStartsWithSixFFBytes() throws {
        let address = try XCTUnwrap(MACAddress("00:1A:2B:3C:4D:5E"))
        let packet = [UInt8](MagicPacket.make(for: address))
        XCTAssertEqual(Array(packet[0..<6]), [UInt8](repeating: 0xFF, count: 6))
    }

    func testPacketRepeatsAddressSixteenTimes() throws {
        let address = try XCTUnwrap(MACAddress("00:1A:2B:3C:4D:5E"))
        let packet = [UInt8](MagicPacket.make(for: address))
        for repetition in 0..<16 {
            let start = 6 + repetition * 6
            XCTAssertEqual(Array(packet[start..<start + 6]), address.bytes, "repetition \(repetition)")
        }
    }

    func testPacketMatchesReferenceBytes() throws {
        let address = try XCTUnwrap(MACAddress("01:23:45:67:89:AB"))
        var reference = [UInt8](repeating: 0xFF, count: 6)
        for _ in 0..<16 { reference += [0x01, 0x23, 0x45, 0x67, 0x89, 0xAB] }
        XCTAssertEqual([UInt8](MagicPacket.make(for: address)), reference)
    }
}
