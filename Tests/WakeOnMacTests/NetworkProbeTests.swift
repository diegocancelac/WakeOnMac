// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import XCTest
import WakeCore
@testable import WakeOnMac

/// Real sockets against this machine. 192.0.2.1 (TEST-NET-1, RFC 5737) is
/// never assigned, so it stands for a device that is off.
final class NetworkProbeTests: XCTestCase {
    private let loopback = IPv4Address(127, 0, 0, 1)
    private let nobody = IPv4Address(192, 0, 2, 1)

    func testPingAnswersFromLoopbackOnly() async {
        let clock = ContinuousClock()
        let start = clock.now
        let answered = await ICMPPinger.answering([loopback, nobody], timeout: .milliseconds(600))
        XCTAssertEqual(answered, [loopback])
        XCTAssertLessThan(clock.now - start, .seconds(2), "the round must respect its timeout")
    }

    func testPingReturnsEarlyWhenEveryHostAnswered() async {
        let clock = ContinuousClock()
        let start = clock.now
        let answered = await ICMPPinger.answering([loopback], timeout: .seconds(5))
        XCTAssertEqual(answered, [loopback])
        XCTAssertLessThan(clock.now - start, .seconds(1))
    }

    func testTCPCountsAcceptedAndRefusedConnectionsAsOn() async throws {
        let listener = try Listener()
        let accepted = TCPEndpoint(address: loopback, port: listener.port)
        let openResult = await TCPProbe.hostAnswers(accepted, timeout: .milliseconds(500))
        XCTAssertTrue(openResult)

        let closedPort = listener.port
        listener.close()
        let refusedResult = await TCPProbe.hostAnswers(TCPEndpoint(address: loopback, port: closedPort),
                                                       timeout: .milliseconds(500))
        XCTAssertTrue(refusedResult, "a refused connection still proves the host is on")
    }

    func testTCPTimesOutForAbsentHost() async {
        let clock = ContinuousClock()
        let start = clock.now
        let result = await TCPProbe.hostAnswers(TCPEndpoint(address: nobody, port: 3389), timeout: .milliseconds(400))
        XCTAssertFalse(result)
        XCTAssertLessThan(clock.now - start, .seconds(2))
    }

    func testStatusCheckerCombinesPingAndTCP() async throws {
        let listener = try Listener()
        let mac = try MACAddress(parsing: "02:11:22:33:44:55")
        let pingable = Device(name: "Loopback", mac: mac, ip: loopback)
        let absent = Device(name: "Absent", mac: mac, ip: nobody, statusPort: 3389)
        let noIP = Device(name: "No IP", mac: mac)
        let checker = StatusChecker(pingTimeout: .milliseconds(500), tcpTimeout: .milliseconds(400))
        let result = await checker.check([pingable, absent, noIP])
        XCTAssertEqual(result[pingable.id], .online)
        XCTAssertEqual(result[absent.id], .offline)
        XCTAssertEqual(result[noIP.id], .unknown)
        _ = listener
    }
}

/// A TCP socket listening on an ephemeral loopback port.
private final class Listener {
    private var fd: Int32
    let port: UInt16

    init() throws {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { throw XCTSkip("cannot create TCP socket") }
        var address = makeSocketAddress(IPv4Address(127, 0, 0, 1))
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let ok = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && listen(fd, 4) == 0 && getsockname(fd, $0, &length) == 0
            }
        }
        guard ok else { Darwin.close(fd); throw XCTSkip("cannot listen on loopback") }
        self.fd = fd
        port = UInt16(bigEndian: address.sin_port)
    }

    func close() {
        if fd >= 0 { Darwin.close(fd); fd = -1 }
    }

    deinit { close() }
}
