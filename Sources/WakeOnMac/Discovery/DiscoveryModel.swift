// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import WakeCore

/// The state of the Discover Devices window. Results stay until the next
/// search, so reopening the window shows them while it searches again.
@MainActor
final class DiscoveryModel: ObservableObject {
    @Published private(set) var devices: [DiscoveredDevice] = []
    @Published private(set) var subnets: [IPv4Subnet] = []
    @Published private(set) var isScanning = false
    @Published private(set) var hasScanned = false

    private let scanner: any SubnetScanning

    init(scanner: any SubnetScanning) {
        self.scanner = scanner
    }

    /// Starts a search unless one is already running.
    @discardableResult
    func scan() -> Task<Void, Never>? {
        guard !isScanning else { return nil }
        isScanning = true
        return Task { [weak self, scanner] in
            let result = await scanner.scan()
            guard let self else { return }
            self.subnets = result.subnets
            self.devices = result.devices
            self.isScanning = false
            self.hasScanned = true
        }
    }
}
