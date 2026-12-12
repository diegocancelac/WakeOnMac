// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import XCTest
@testable import WakeCore
@testable import WakeOnMac

/// Exercises the UDP name query over real sockets: a responder on loopback
/// answers like an mDNS host, and an address nobody uses must not delay the
/// result beyond the timeout.
final class UDPNameQueryTests: XCTestCase {
    func testCollectsAnswerAndRespectsTimeout() throws {
        let responder = try LoopbackResponder(name: "Diegos-MacBook-Pro.local")
        let loopback = IPv4Address(127, 0, 0, 1)
        let nobody = IPv4Address(192, 0, 2, 1)

        let clock = ContinuousClock()
        let start = clock.now
        let names = UDPNameQuery.run([loopback, nobody], port: responder.port, timeout: .milliseconds(500),
                                     request: { MDNSReverseQuery.query(for: $0, id: 0x4242) },
                                     parse: MDNSReverseQuery.parseResponse)
        let elapsed = clock.now - start

        XCTAssertEqual(names, [loopback: "Diegos-MacBook-Pro.local"])
        XCTAssertLessThan(elapsed, .milliseconds(900))
        XCTAssertEqual(responder.requestsSeen(), 1)
    }
}

/// Answers every query it receives with a PTR record for `name`.
private final class LoopbackResponder: @unchecked Sendable {
    let port: UInt16
    private let fd: Int32
    private let lock = NSLock()
    private var requests = 0

    init(name: String) throws {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw XCTSkip("cannot create UDP socket") }
        var address = makeSocketAddress(IPv4Address(127, 0, 0, 1))
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && getsockname(fd, $0, &length) == 0
            }
        }
        guard bound else { close(fd); throw XCTSkip("cannot bind loopback socket") }
        self.fd = fd
        port = UInt16(bigEndian: address.sin_port)

        let thread = Thread { [self] in serve(name: name) }
        thread.start()
    }

    deinit { close(fd) }

    func requestsSeen() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return requests
    }

    private func serve(name: String) {
        var buffer = [UInt8](repeating: 0, count: 2048)
        while true {
            var source = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = buffer.withUnsafeMutableBytes { bytes in
                withUnsafeMutablePointer(to: &source) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        recvfrom(fd, bytes.baseAddress, bytes.count, 0, $0, &length)
                    }
                }
            }
            guard count >= 12 else { return }
            lock.lock()
            requests += 1
            lock.unlock()

            let query = Array(buffer[0..<count])
            var response = query
            response[2] = 0x84  // response, authoritative
            response[6] = 0; response[7] = 1
            let target = DNSMessage.encode(name: name)
            response += [0xC0, 0x0C, 0x00, 0x0C, 0x00, 0x01, 0, 0, 0, 10, 0, UInt8(target.count)] + target
            _ = response.withUnsafeBytes { bytes in
                withUnsafePointer(to: &source) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, bytes.baseAddress, bytes.count, 0, $0, length)
                    }
                }
            }
        }
    }
}
