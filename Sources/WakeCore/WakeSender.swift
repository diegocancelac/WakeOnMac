// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Sends the wake-up request for a device. The app only talks to this
/// protocol, so other transports (such as a relay that wakes devices from
/// outside the network) can be added without changing it.
public protocol WakeSender: Sendable {
    func wake(_ device: Device) async throws
}
