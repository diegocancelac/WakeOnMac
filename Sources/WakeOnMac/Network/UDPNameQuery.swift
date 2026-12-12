// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import WakeCore

/// Sends one small UDP query to each address from a single socket and
/// collects the first reply per address that `parse` turns into a name.
/// Returns when every address answered or `timeout` passes.
enum UDPNameQuery {
    static func run(_ addresses: [IPv4Address], port: UInt16, timeout: Duration,
                    request: (IPv4Address) -> [UInt8],
                    parse: ([UInt8]) -> String?) -> [IPv4Address: String] {
        guard !addresses.isEmpty else { return [:] }
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return [:] }
        defer { close(fd) }

        for address in addresses {
            let packet = request(address)
            var destination = makeSocketAddress(address, port: port)
            _ = packet.withUnsafeBytes { bytes in
                withUnsafePointer(to: &destination) { pointer in
                    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        sendto(fd, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }

        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        var pending = Set(addresses)
        var names: [IPv4Address: String] = [:]
        var buffer = [UInt8](repeating: 0, count: 2048)

        while !pending.isEmpty {
            let remaining = deadline - clock.now
            guard remaining > .zero else { break }
            var descriptor = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, max(remaining.pollMilliseconds, 1))
            if ready < 0 {
                if errno == EINTR { continue }
                break
            }
            guard ready > 0 else { continue }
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
                let address = IPv4Address(value: UInt32(bigEndian: source.sin_addr.s_addr))
                guard pending.contains(address), let name = parse(Array(buffer[0..<count])) else { continue }
                pending.remove(address)
                names[address] = name
            }
        }
        return names
    }
}
