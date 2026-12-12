// SPDX-License-Identifier: GPL-3.0-or-later

import WakeCore

protocol StatusChecking: Sendable {
    func check(_ devices: [Device]) async -> [Device.ID: DeviceStatus]
}

/// One status round: ping every IP at once, then try the TCP port of the
/// devices that did not answer, all in parallel. At most about
/// `pingTimeout + tcpTimeout`.
struct StatusChecker: StatusChecking {
    var pingTimeout: Duration = .seconds(1)
    var tcpTimeout: Duration = .seconds(1)

    func check(_ devices: [Device]) async -> [Device.ID: DeviceStatus] {
        let pingAnswered = await ICMPPinger.answering(StatusRound.pingTargets(for: devices), timeout: pingTimeout)
        let endpoints = StatusRound.tcpTargets(for: devices, pingAnswered: pingAnswered)
        let timeout = tcpTimeout
        let tcpAnswered = await withTaskGroup(of: TCPEndpoint?.self) { group in
            for endpoint in endpoints {
                group.addTask { await TCPProbe.hostAnswers(endpoint, timeout: timeout) ? endpoint : nil }
            }
            var answered = Set<TCPEndpoint>()
            for await endpoint in group {
                if let endpoint { answered.insert(endpoint) }
            }
            return answered
        }
        return StatusRound.statuses(for: devices, pingAnswered: pingAnswered, tcpAnswered: tcpAnswered)
    }
}
