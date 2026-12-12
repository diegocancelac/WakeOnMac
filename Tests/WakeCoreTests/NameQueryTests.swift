// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class MDNSReverseQueryTests: XCTestCase {
    func testQueryLayout() {
        let query = MDNSReverseQuery.query(for: IPv4Address(192, 168, 1, 20), id: 0x1234)
        XCTAssertEqual(MDNSReverseQuery.reverseName(for: IPv4Address(192, 168, 1, 20)), "20.1.168.192.in-addr.arpa")
        XCTAssertEqual(Array(query[0..<12]), [0x12, 0x34, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(DNSMessage.decodeName(in: query, at: 12)?.name, "20.1.168.192.in-addr.arpa")
        XCTAssertEqual(Array(query.suffix(4)), [0x00, 0x0C, 0x00, 0x01])
    }

    func testParsesResponseWithEchoedQuestionAndCompression() {
        // A legacy unicast response repeats the question; the answer's name
        // points to it (0xC00C) and the data is a full name.
        var response: [UInt8] = [0x12, 0x34, 0x84, 0x00, 0, 1, 0, 1, 0, 0, 0, 0]
        response += DNSMessage.encode(name: "20.1.168.192.in-addr.arpa") + [0x00, 0x0C, 0x00, 0x01]
        let target = DNSMessage.encode(name: "Diegos-MacBook-Pro.local")
        response += [0xC0, 0x0C, 0x00, 0x0C, 0x00, 0x01, 0, 0, 0, 10, 0, UInt8(target.count)] + target
        XCTAssertEqual(MDNSReverseQuery.parseResponse(response), "Diegos-MacBook-Pro.local")
    }

    func testParsesResponseWithoutQuestion() {
        var response: [UInt8] = [0, 0, 0x84, 0x00, 0, 0, 0, 1, 0, 0, 0, 0]
        let owner = DNSMessage.encode(name: "20.1.168.192.in-addr.arpa")
        // An A record comes first and is skipped; the PTR record has the
        // cache-flush bit set in its class.
        let other: [UInt8] = owner + [0x00, 0x01, 0x00, 0x01, 0, 0, 0, 10, 0, 4, 192, 168, 1, 20]
        response[7] = 2
        let target = DNSMessage.encode(name: "nas.local")
        response += other + owner + [0x00, 0x0C, 0x80, 0x01, 0, 0, 0, 10, 0, UInt8(target.count)] + target
        XCTAssertEqual(MDNSReverseQuery.parseResponse(response), "nas.local")
    }

    func testRejectsQueriesAndMalformedResponses() {
        XCTAssertNil(MDNSReverseQuery.parseResponse(MDNSReverseQuery.query(for: IPv4Address(10, 0, 0, 1), id: 1)))
        XCTAssertNil(MDNSReverseQuery.parseResponse([0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0, 3, 0x61]))
        XCTAssertNil(MDNSReverseQuery.parseResponse([]))
        // A pointer loop must not hang.
        let loop: [UInt8] = [0, 0, 0x84, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0xC0, 12]
        XCTAssertNil(MDNSReverseQuery.parseResponse(loop))
    }
}

final class NetBIOSNodeStatusTests: XCTestCase {
    func testRequestLayout() {
        let request = NetBIOSNodeStatus.request(id: 0xABCD)
        XCTAssertEqual(request.count, 50)
        XCTAssertEqual(Array(request[0..<12]), [0xAB, 0xCD, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(request[12], 32)
        XCTAssertEqual(String(decoding: request[13..<17], as: UTF8.self), "CKAA", "'*' is 0x2A")
        XCTAssertEqual(String(decoding: request[17..<45], as: UTF8.self), String(repeating: "A", count: 28))
        XCTAssertEqual(Array(request.suffix(5)), [0, 0x00, 0x21, 0x00, 0x01])
    }

    private func entry(_ name: String, suffix: UInt8, group: Bool) -> [UInt8] {
        let padded = Array(name.utf8) + [UInt8](repeating: 0x20, count: 15 - name.utf8.count)
        return padded + [suffix, group ? 0x84 : 0x04, 0x00]
    }

    private func response(_ entries: [[UInt8]]) -> [UInt8] {
        var bytes: [UInt8] = [0xAB, 0xCD, 0x84, 0x00, 0, 0, 0, 1, 0, 0, 0, 0]
        bytes += Array(NetBIOSNodeStatus.request(id: 0)[12..<46])  // the encoded name
        var data: [UInt8] = [UInt8(entries.count)] + entries.flatMap { $0 }
        data += [UInt8](repeating: 0, count: 46)  // statistics
        bytes += [0x00, 0x21, 0x00, 0x01, 0, 0, 0, 0, UInt8(data.count >> 8), UInt8(data.count & 0xFF)] + data
        return bytes
    }

    func testPicksTheWorkstationName() {
        let bytes = response([
            entry("WORKGROUP", suffix: 0x00, group: true),
            entry("DESKTOP-7QF2K", suffix: 0x20, group: false),
            entry("DESKTOP-7QF2K", suffix: 0x00, group: false),
        ])
        XCTAssertEqual(NetBIOSNodeStatus.parseResponse(bytes), "DESKTOP-7QF2K")
    }

    func testFallsBackToFirstUniqueName() {
        XCTAssertEqual(NetBIOSNodeStatus.parseResponse(response([entry("NAS", suffix: 0x20, group: false)])), "NAS")
        XCTAssertNil(NetBIOSNodeStatus.parseResponse(response([entry("WORKGROUP", suffix: 0x00, group: true)])))
    }

    func testRejectsTruncatedResponse() {
        let bytes = response([entry("DESKTOP-7QF2K", suffix: 0x00, group: false)])
        XCTAssertNil(NetBIOSNodeStatus.parseResponse(Array(bytes.prefix(60))))
        XCTAssertNil(NetBIOSNodeStatus.parseResponse(NetBIOSNodeStatus.request(id: 1)), "a request is not a response")
    }
}
