// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if canImport(Darwin)
private let datagramSocketType = SOCK_DGRAM
#else
private let datagramSocketType = Int32(SOCK_DGRAM.rawValue)
#endif

/// Sends the magic packet as a UDP datagram to the device's broadcast
/// address and port, a few times, since UDP delivery is not guaranteed.
public struct UDPWakeSender: WakeSender {
    public var repeatCount: Int
    public var interval: Duration

    public init(repeatCount: Int = 3, interval: Duration = .milliseconds(20)) {
        self.repeatCount = max(repeatCount, 1)
        self.interval = interval
    }

    public func wake(_ device: Device) async throws {
        let packet = MagicPacket.make(for: device.mac)
        for attempt in 0..<repeatCount {
            if attempt > 0 { try await Task.sleep(for: interval) }
            try Self.send(packet, to: device.broadcast, port: device.wakePort)
        }
    }

    /// Sends one datagram. Does not block: UDP `sendto` returns as soon as
    /// the packet is queued.
    public static func send(_ payload: Data, to address: IPv4Address, port: UInt16) throws {
        let fd = socket(AF_INET, datagramSocketType, Int32(IPPROTO_UDP))
        guard fd >= 0 else { throw WakeError.socketFailed(errno: errno) }
        defer { close(fd) }

        var enable: Int32 = 1
        guard setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &enable, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
            throw WakeError.socketFailed(errno: errno)
        }

        var destination = sockaddr_in()
        #if canImport(Darwin)
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = port.bigEndian
        destination.sin_addr.s_addr = address.value.bigEndian

        let sent = payload.withUnsafeBytes { buffer in
            withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, buffer.baseAddress, buffer.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        guard sent == payload.count else { throw WakeError.sendFailed(errno: sent < 0 ? errno : EIO) }
    }
}

public enum WakeError: Error, Equatable, Sendable {
    case socketFailed(errno: Int32)
    case sendFailed(errno: Int32)

    /// macOS answers "No route to host" when the Local Network permission
    /// has been denied.
    public var mayBeLocalNetworkDenied: Bool {
        if case .sendFailed(let code) = self { return code == EHOSTUNREACH || code == EPERM }
        return false
    }
}
