// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import WakeCore

/// Pings many hosts at once with one unprivileged ICMP socket
/// (`SOCK_DGRAM` + `IPPROTO_ICMP`), without launching `ping`.
enum ICMPPinger {
    /// The addresses that answered before `timeout`. Hosts that have not
    /// answered halfway through get a second request, in case the first
    /// one was lost while the Mac resolved their MAC address.
    static func answering(_ targets: [IPv4Address], timeout: Duration = .seconds(1)) async -> Set<IPv4Address> {
        let unique = Array(Set(targets))
        guard !unique.isEmpty else { return [] }
        return await runBlocking { run(unique, timeout: timeout) }
    }

    private static func run(_ targets: [IPv4Address], timeout: Duration) -> Set<IPv4Address> {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard fd >= 0 else { return [] }
        defer { close(fd) }

        let identifier = UInt16.random(in: .min ... .max)
        let clock = ContinuousClock()
        let start = clock.now
        let deadline = start + timeout
        let resendAt = start + timeout / 2
        var resent = false
        var pending = Set(targets)
        var answered = Set<IPv4Address>()

        func send(to addresses: [IPv4Address]) {
            for (index, address) in addresses.enumerated() {
                let packet = ICMPEcho.request(identifier: identifier, sequence: UInt16(truncatingIfNeeded: index),
                                              payload: Array("WakeOnMac".utf8))
                var destination = makeSocketAddress(address)
                _ = packet.withUnsafeBytes { bytes in
                    withUnsafePointer(to: &destination) { pointer in
                        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
            }
        }

        send(to: targets)
        var buffer = [UInt8](repeating: 0, count: 1500)

        while !pending.isEmpty {
            let now = clock.now
            if now >= deadline { break }
            if !resent, now >= resendAt {
                send(to: Array(pending))
                resent = true
            }
            let wakeUp = resent ? deadline : resendAt
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, max((wakeUp - now).pollMilliseconds, 1))
            if ready < 0 {
                if errno == EINTR { continue }
                break
            }
            guard ready > 0 else { continue }

            // Read every datagram already queued.
            while true {
                var source = sockaddr_in()
                var length = socklen_t(MemoryLayout<sockaddr_in>.size)
                let count = buffer.withUnsafeMutableBytes { bytes in
                    withUnsafeMutablePointer(to: &source) { pointer in
                        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            recvfrom(fd, bytes.baseAddress, bytes.count, MSG_DONTWAIT, $0, &length)
                        }
                    }
                }
                guard count > 0 else { break }
                // The identifier is not checked: any echo reply from a host
                // being pinged shows that it is on.
                guard ICMPEcho.parseReply(Array(buffer[0..<count])) != nil else { continue }
                let address = IPv4Address(value: UInt32(bigEndian: source.sin_addr.s_addr))
                if pending.remove(address) != nil {
                    answered.insert(address)
                }
            }
        }
        return answered
    }
}
