// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A 48-bit hardware (Ethernet) address.
///
/// Accepted input formats (case-insensitive, surrounding whitespace ignored):
/// - `AA:BB:CC:DD:EE:FF` or `AA-BB-CC-DD-EE-FF`, where each octet may have
///   one or two digits (`arp -an` prints `0:1a:2b:3:4:5`)
/// - `AABB.CCDD.EEFF` (Cisco notation)
/// - `AABBCCDDEEFF`
///
/// The canonical form is upper case with colons: `AA:BB:CC:DD:EE:FF`.
/// Only unicast addresses are accepted: a magic packet must name one network card.
public struct MACAddress: Hashable, Sendable {
    public static let byteCount = 6

    public let bytes: [UInt8]

    /// Why a string or byte sequence is not a usable device address.
    public enum ParseError: Error, Equatable, Sendable {
        /// Not one of the accepted formats, or not six bytes.
        case invalidFormat
        /// `00:00:00:00:00:00`.
        case allZeros
        /// `FF:FF:FF:FF:FF:FF`.
        case broadcast
        /// The least significant bit of the first octet is set (group address).
        case multicast
    }

    public init?(bytes: [UInt8]) {
        guard let address = try? MACAddress(validating: bytes) else { return nil }
        self = address
    }

    public init?(_ string: String) {
        guard let address = try? MACAddress(parsing: string) else { return nil }
        self = address
    }

    /// Parses `string`, reporting why it was rejected.
    public init(parsing string: String) throws {
        guard let bytes = Self.parse(string.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw ParseError.invalidFormat
        }
        try self.init(validating: bytes)
    }

    /// Accepts six bytes that form a unicast address, reporting why they were rejected.
    public init(validating bytes: [UInt8]) throws {
        guard bytes.count == Self.byteCount else { throw ParseError.invalidFormat }
        if bytes.allSatisfy({ $0 == 0x00 }) { throw ParseError.allZeros }
        if bytes.allSatisfy({ $0 == 0xFF }) { throw ParseError.broadcast }
        if bytes[0] & 0x01 != 0 { throw ParseError.multicast }
        self.bytes = bytes
    }

    /// Returns the canonical form of `string`, or `nil` if it is not a valid address.
    public static func normalize(_ string: String) -> String? {
        MACAddress(string)?.description
    }

    public static func isValid(_ string: String) -> Bool {
        MACAddress(string) != nil
    }

    private static func parse(_ string: String) -> [UInt8]? {
        let separators: [Character] = [":", "-", "."]
        let used = separators.filter { string.contains($0) }

        switch used {
        case []:
            return parseGroups([Substring(string)], digitsPerGroup: 12...12)
        case [":"], ["-"]:
            return parseGroups(string.split(separator: used[0], omittingEmptySubsequences: false),
                               digitsPerGroup: 1...2, expectedGroups: 6)
        case ["."]:
            return parseGroups(string.split(separator: ".", omittingEmptySubsequences: false),
                               digitsPerGroup: 4...4, expectedGroups: 3)
        default:
            return nil
        }
    }

    /// Parses hexadecimal groups into bytes. Groups of one or two digits are
    /// one byte each; longer groups are split into two-digit bytes.
    private static func parseGroups(_ groups: [Substring],
                                    digitsPerGroup: ClosedRange<Int>,
                                    expectedGroups: Int? = nil) -> [UInt8]? {
        if let expectedGroups, groups.count != expectedGroups { return nil }
        var bytes: [UInt8] = []
        for group in groups {
            guard digitsPerGroup.contains(group.count),
                  group.allSatisfy(\.isHexDigit),
                  group.allSatisfy(\.isASCII) else { return nil }
            if group.count <= 2 {
                guard let byte = UInt8(group, radix: 16) else { return nil }
                bytes.append(byte)
            } else {
                var index = group.startIndex
                while index < group.endIndex {
                    let next = group.index(index, offsetBy: 2)
                    guard let byte = UInt8(group[index..<next], radix: 16) else { return nil }
                    bytes.append(byte)
                    index = next
                }
            }
        }
        return bytes.count == byteCount ? bytes : nil
    }
}

extension MACAddress: CustomStringConvertible {
    public var description: String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
    }
}

extension MACAddress: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let address = MACAddress(string) else {
            throw DecodingError.dataCorruptedError(in: container,
                                                   debugDescription: "Invalid MAC address: \(string)")
        }
        self = address
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
