// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import WakeCore

enum TCPProbe {
    /// Whether the host answers on `endpoint` before `timeout`. An accepted
    /// connection and a refused one both count: either way the host is on.
    static func hostAnswers(_ endpoint: TCPEndpoint, timeout: Duration = .seconds(1)) async -> Bool {
        await runBlocking { run(endpoint, timeout: timeout) }
    }

    private static func run(_ endpoint: TCPEndpoint, timeout: Duration) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var noSignal: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size))
        guard fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) == 0 else { return false }

        var destination = makeSocketAddress(endpoint.address, port: endpoint.port)
        let result = withUnsafePointer(to: &destination) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if result == 0 || errno == ECONNREFUSED { return true }
        guard errno == EINPROGRESS else { return false }

        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        var descriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        while true {
            let ready = poll(&descriptor, 1, (deadline - clock.now).pollMilliseconds)
            if ready > 0 { break }
            if ready == 0 { return false }
            if errno != EINTR { return false }
        }

        var error: Int32 = 0
        var length = socklen_t(MemoryLayout<Int32>.size)
        guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) == 0 else { return false }
        return error == 0 || error == ECONNREFUSED
    }
}
