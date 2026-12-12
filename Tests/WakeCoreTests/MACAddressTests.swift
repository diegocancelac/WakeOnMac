// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class MACAddressTests: XCTestCase {
    private let expected: [UInt8] = [0x00, 0x1A, 0x2B, 0x3C, 0x4D, 0x5E]

    func testAcceptsCommonFormats() {
        let inputs = [
            "00:1A:2B:3C:4D:5E",
            "00:1a:2b:3c:4d:5e",
            "00-1A-2B-3C-4D-5E",
            "001A.2B3C.4D5E",
            "001a2b3c4d5e",
            "  00:1A:2B:3C:4D:5E\n",
        ]
        for input in inputs {
            XCTAssertEqual(MACAddress(input)?.bytes, expected, "input: \(input.debugDescription)")
        }
    }

    func testAcceptsSingleDigitOctetsFromArp() {
        XCTAssertEqual(MACAddress("0:1a:2b:3c:4d:5e")?.bytes, expected)
        XCTAssertEqual(MACAddress.normalize("a:b:c:d:e:f"), "0A:0B:0C:0D:0E:0F")
    }

    func testNormalizesToUpperCaseWithColons() {
        XCTAssertEqual(MACAddress.normalize("00-1a-2b-3c-4d-5e"), "00:1A:2B:3C:4D:5E")
        XCTAssertEqual(MACAddress.normalize("001a.2b3c.4d5e"), "00:1A:2B:3C:4D:5E")
        XCTAssertEqual(MACAddress.normalize("001A2B3C4D5E"), "00:1A:2B:3C:4D:5E")
    }

    func testRejectsInvalidInput() {
        let inputs = [
            "",
            "   ",
            "00:1A:2B:3C:4D",            // too few octets
            "00:1A:2B:3C:4D:5E:6F",      // too many octets
            "00:1A:2B:3C:4D:5G",         // non-hex digit
            "00:1A:2B:3C:4D:",           // empty octet
            "000:1A:2B:3C:4D:5E",        // three-digit octet
            "00:1A-2B:3C:4D:5E",         // mixed separators
            "001A2B3C4D5",               // 11 digits
            "001A2B3C4D5E0",             // 13 digits
            "001A.2B3C.4D5",             // short Cisco group
            "001A.2B3C",                 // two Cisco groups
            "00 1A 2B 3C 4D 5E",         // spaces are not separators
            "+0:1A:2B:3C:4D:5E",         // sign is not a digit
            "００:1A:2B:3C:4D:5E",         // full-width digits
            "00:00:00:00:00:00",         // all zeros
            "FF:FF:FF:FF:FF:FF",         // broadcast
            "01:00:5E:00:00:FB",         // IPv4 multicast
            "33:33:00:00:00:01",         // IPv6 multicast
        ]
        for input in inputs {
            XCTAssertNil(MACAddress(input), "input: \(input.debugDescription)")
            XCTAssertFalse(MACAddress.isValid(input))
        }
    }

    func testReportsWhyAnAddressWasRejected() {
        XCTAssertThrowsError(try MACAddress(parsing: "nonsense")) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .invalidFormat)
        }
        XCTAssertThrowsError(try MACAddress(parsing: "00:00:00:00:00:00")) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .allZeros)
        }
        XCTAssertThrowsError(try MACAddress(parsing: "ff:ff:ff:ff:ff:ff")) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .broadcast)
        }
        XCTAssertThrowsError(try MACAddress(parsing: "01:00:5E:00:00:FB")) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .multicast)
        }
        XCTAssertThrowsError(try MACAddress(validating: [0x03, 0, 0, 0, 0, 1])) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .multicast)
        }
        XCTAssertThrowsError(try MACAddress(validating: [0x00, 0x11])) {
            XCTAssertEqual($0 as? MACAddress.ParseError, .invalidFormat)
        }
    }

    func testRejectsMulticastBitInFirstOctet() {
        for firstOctet in stride(from: UInt8(1), through: 0xFD, by: 2) {
            XCTAssertNil(MACAddress(bytes: [firstOctet, 0x11, 0x22, 0x33, 0x44, 0x55]),
                         "first octet \(firstOctet)")
        }
    }

    func testAcceptsLocallyAdministeredAddress() throws {
        let address = try MACAddress(parsing: "02:11:22:33:44:55")
        XCTAssertEqual(address.bytes, [0x02, 0x11, 0x22, 0x33, 0x44, 0x55])
        XCTAssertEqual(address.description, "02:11:22:33:44:55")
        XCTAssertEqual(MACAddress.normalize("da-a1-19-00-00-01"), "DA:A1:19:00:00:01")
    }

    func testRejectsWrongByteCount() {
        XCTAssertNil(MACAddress(bytes: [2, 2, 3, 4, 5]))
        XCTAssertNil(MACAddress(bytes: [2, 2, 3, 4, 5, 6, 7]))
        XCTAssertNotNil(MACAddress(bytes: [2, 2, 3, 4, 5, 6]))
    }

    func testCodableUsesCanonicalString() throws {
        let address = try XCTUnwrap(MACAddress("00-1a-2b-3c-4d-5e"))
        let data = try JSONEncoder().encode([address])
        XCTAssertEqual(String(decoding: data, as: UTF8.self), #"["00:1A:2B:3C:4D:5E"]"#)
        XCTAssertEqual(try JSONDecoder().decode([MACAddress].self, from: data), [address])
    }

    func testDecodingRejectsInvalidString() {
        let data = Data(#"["not a mac"]"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode([MACAddress].self, from: data))
    }
}
