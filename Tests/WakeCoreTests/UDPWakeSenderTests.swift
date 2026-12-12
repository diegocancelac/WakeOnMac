// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

#if canImport(Darwin)
private let datagramSocketType = SOCK_DGRAM
#else
private let datagramSocketType = Int32(SOCK_DGRAM.rawValue)
#endif

/// A UDP socket bound to an ephemeral port on 127.0.0.1.
private final class LoopbackReceiver {
    let fd: Int32
    let port: UInt16

    init() throws {
        let fd = socket(AF_INET, datagramSocketType, Int32(IPPROTO_UDP))
        guard fd >= 0 else { throw XCTSkip("cannot create UDP socket") }

        var address = sockaddr_in()
        #if canImport(Darwin)
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = IPv4Address(127, 0, 0, 1).value.bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && getsockname(fd, $0, &length) == 0
            }
        }
        guard bound else { close(fd); throw XCTSkip("cannot bind loopback socket") }
        self.fd = fd
        port = UInt16(bigEndian: address.sin_port)

        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    }

    deinit { close(fd) }

    func receive() -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: 2048)
        let count = buffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress, $0.count, 0) }
        return count >= 0 ? Array(buffer[0..<count]) : nil
    }
}

final class UDPWakeSenderTests: XCTestCase {
    func testSendsMagicPacketToBroadcastAddressAndPort() async throws {
        let receiver = try LoopbackReceiver()
        let mac = try MACAddress(parsing: "00:1A:2B:3C:4D:5E")
        let device = Device(name: "Test", mac: mac, ip: IPv4Address(192, 0, 2, 1),
                            broadcast: IPv4Address(127, 0, 0, 1), wakePort: receiver.port)

        try await UDPWakeSender(repeatCount: 3, interval: .milliseconds(1)).wake(device)

        let expected = [UInt8](MagicPacket.make(for: mac))
        for attempt in 0..<3 {
            let datagram = try XCTUnwrap(receiver.receive(), "datagram \(attempt)")
            XCTAssertEqual(datagram.count, 102)
            XCTAssertEqual(datagram, expected)
        }
    }

    func testLocalNetworkHint() {
        XCTAssertTrue(WakeError.sendFailed(errno: EHOSTUNREACH).mayBeLocalNetworkDenied)
        XCTAssertFalse(WakeError.sendFailed(errno: ENETDOWN).mayBeLocalNetworkDenied)
        XCTAssertFalse(WakeError.socketFailed(errno: EHOSTUNREACH).mayBeLocalNetworkDenied)
    }
}
