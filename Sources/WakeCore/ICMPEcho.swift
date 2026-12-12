// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// ICMP echo request and reply (ping) messages for IPv4.
public enum ICMPEcho {
    public static let requestType: UInt8 = 8
    public static let replyType: UInt8 = 0
    public static let headerLength = 8

    /// An echo request with a valid checksum.
    public static func request(identifier: UInt16, sequence: UInt16, payload: [UInt8] = []) -> [UInt8] {
        var packet: [UInt8] = [
            requestType, 0,  // type, code
            0, 0,            // checksum, filled in below
            UInt8(identifier >> 8), UInt8(identifier & 0xFF),
            UInt8(sequence >> 8), UInt8(sequence & 0xFF),
        ]
        packet += payload
        let sum = checksum(packet)
        packet[2] = UInt8(sum >> 8)
        packet[3] = UInt8(sum & 0xFF)
        return packet
    }

    /// The Internet checksum (RFC 1071): one's complement of the one's
    /// complement sum of 16-bit big-endian words.
    public static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var index = 0
        while index + 1 < bytes.count {
            sum += UInt32(bytes[index]) << 8 | UInt32(bytes[index + 1])
            index += 2
        }
        if index < bytes.count {
            sum += UInt32(bytes[index]) << 8
        }
        while sum >> 16 != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
        return ~UInt16(sum)
    }

    public struct Reply: Equatable, Sendable {
        public let identifier: UInt16
        public let sequence: UInt16
    }

    /// Parses an echo reply. macOS includes the IPv4 header in what a
    /// datagram ICMP socket receives, so it is skipped when present.
    /// Returns `nil` for anything else or for a bad checksum.
    public static func parseReply(_ bytes: [UInt8]) -> Reply? {
        var message = bytes[...]
        if let first = message.first, first >> 4 == 4 {
            let headerLength = Int(first & 0x0F) * 4
            guard headerLength >= 20, message.count >= headerLength + Self.headerLength else { return nil }
            message = message.dropFirst(headerLength)
        }
        let icmp = Array(message)
        guard icmp.count >= Self.headerLength,
              icmp[0] == replyType, icmp[1] == 0,
              checksum(icmp) == 0 else { return nil }
        return Reply(identifier: UInt16(icmp[4]) << 8 | UInt16(icmp[5]),
                     sequence: UInt16(icmp[6]) << 8 | UInt16(icmp[7]))
    }
}
