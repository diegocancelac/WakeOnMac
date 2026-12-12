// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import WakeCore

enum HostNames {
    /// Reverse DNS names, best effort: lookups still running when `timeout`
    /// passes are left out of the result.
    static func lookup(_ addresses: [IPv4Address], timeout: Duration) async -> [IPv4Address: String] {
        guard !addresses.isEmpty else { return [:] }
        let results = Results()
        let group = DispatchGroup()
        for address in addresses {
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                if let name = reverseLookup(address) {
                    results.set(name, for: address)
                }
                group.leave()
            }
        }
        let milliseconds = Int(timeout.pollMilliseconds)
        return await runBlocking {
            _ = group.wait(timeout: .now() + .milliseconds(milliseconds))
            return results.snapshot()
        }
    }

    private static func reverseLookup(_ address: IPv4Address) -> String? {
        var socketAddress = makeSocketAddress(address)
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let status = withUnsafePointer(to: &socketAddress) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getnameinfo($0, socklen_t(MemoryLayout<sockaddr_in>.size),
                            &host, socklen_t(host.count), nil, 0, NI_NAMEREQD)
            }
        }
        guard status == 0 else { return nil }
        let name = String(cString: host)
        return name.isEmpty || name == address.description ? nil : name
    }

    private final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var names: [IPv4Address: String] = [:]

        func set(_ name: String, for address: IPv4Address) {
            lock.lock()
            names[address] = name
            lock.unlock()
        }

        func snapshot() -> [IPv4Address: String] {
            lock.lock()
            defer { lock.unlock() }
            return names
        }
    }
}
