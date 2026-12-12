// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The Wake-on-LAN "magic packet": six `0xFF` bytes followed by the target
/// MAC address repeated sixteen times.
public enum MagicPacket {
    public static let headerLength = 6
    public static let repetitions = 16
    /// 6 + 16 × 6 = 102 bytes.
    public static let length = headerLength + repetitions * MACAddress.byteCount

    public static func make(for address: MACAddress) -> Data {
        var data = Data(repeating: 0xFF, count: headerLength)
        data.reserveCapacity(length)
        for _ in 0..<repetitions {
            data.append(contentsOf: address.bytes)
        }
        return data
    }
}
