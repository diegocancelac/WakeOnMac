// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Dispatch
import WakeCore

/// Runs blocking socket work on a GCD queue, so it never holds the main
/// thread or a thread of Swift's cooperative pool.
func runBlocking<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            continuation.resume(returning: work())
        }
    }
}

extension Duration {
    /// Whole milliseconds, at least 0, for `poll()`.
    var pollMilliseconds: Int32 {
        let (seconds, attoseconds) = components
        let milliseconds = seconds * 1000 + attoseconds / 1_000_000_000_000_000
        return Int32(clamping: max(milliseconds, 0))
    }
}

func makeSocketAddress(_ address: IPv4Address, port: UInt16 = 0) -> sockaddr_in {
    var socketAddress = sockaddr_in()
    socketAddress.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    socketAddress.sin_family = sa_family_t(AF_INET)
    socketAddress.sin_port = port.bigEndian
    socketAddress.sin_addr.s_addr = address.value.bigEndian
    return socketAddress
}
