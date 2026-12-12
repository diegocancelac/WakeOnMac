// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A resolved entry of the system ARP table: which hardware address answers
/// for an IPv4 address on the local network.
public struct ARPEntry: Hashable, Sendable {
    public let ip: IPv4Address
    public let mac: MACAddress
    public let interface: String?

    public init(ip: IPv4Address, mac: MACAddress, interface: String? = nil) {
        self.ip = ip
        self.mac = mac
        self.interface = interface
    }
}

/// Reads the ARP table from either of the two forms macOS offers.
/// Incomplete entries and broadcast or multicast addresses are skipped.
public enum ARPTableParser {
    private static let arpLine = try! NSRegularExpression(
        pattern: #"\((\d{1,3}(?:\.\d{1,3}){3})\) at ([0-9A-Fa-f]{1,2}(?::[0-9A-Fa-f]{1,2}){5}) on (\S+)"#)

    /// Parses the output of `arp -an`, which omits leading zeros in each
    /// octet (`0:1a:2b:3:4:5`); the MAC addresses come back normalized.
    public static func parse(arpOutput: String) -> [ARPEntry] {
        var entries: [ARPEntry] = []
        for line in arpOutput.split(whereSeparator: \.isNewline) {
            let text = String(line)
            let range = NSRange(text.startIndex..., in: text)
            guard let match = arpLine.firstMatch(in: text, range: range),
                  let ipRange = Range(match.range(at: 1), in: text),
                  let macRange = Range(match.range(at: 2), in: text),
                  let interfaceRange = Range(match.range(at: 3), in: text),
                  let ip = IPv4Address(String(text[ipRange])),
                  let mac = MACAddress(String(text[macRange])) else { continue }
            entries.append(ARPEntry(ip: ip, mac: mac, interface: String(text[interfaceRange])))
        }
        return entries
    }

    /// Parses the routing messages returned by
    /// `sysctl(CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RTF_LLINFO)`.
    ///
    /// Each message is an `rt_msghdr` (whose first field, `rtm_msglen`, is
    /// the message length in host byte order) followed by the destination
    /// `sockaddr_in` and the gateway `sockaddr_dl`, each padded to four
    /// bytes. `headerSize` is `MemoryLayout<rt_msghdr>.size`.
    public static func parse(routingMessages bytes: [UInt8], headerSize: Int) -> [ARPEntry] {
        let afInet: UInt8 = 2
        let afLink: UInt8 = 18
        var entries: [ARPEntry] = []
        var offset = 0

        while offset + 2 <= bytes.count {
            let messageLength = Int(UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8)
            guard messageLength > 0, offset + messageLength <= bytes.count else { break }
            defer { offset += messageLength }
            let end = offset + messageLength

            // Destination: sockaddr_in.
            let inet = offset + headerSize
            guard inet + 8 <= end, bytes[inet + 1] == afInet else { continue }
            let ip = IPv4Address(bytes[inet + 4], bytes[inet + 5], bytes[inet + 6], bytes[inet + 7])

            // Gateway: sockaddr_dl, with the interface name and then the
            // hardware address in sdl_data (which starts at byte 8).
            let link = inet + roundUp(Int(bytes[inet]))
            guard link + 8 <= end, bytes[link + 1] == afLink else { continue }
            let nameLength = Int(bytes[link + 5])
            let addressLength = Int(bytes[link + 6])
            let data = link + 8
            guard addressLength == MACAddress.byteCount, data + nameLength + addressLength <= end,
                  let mac = MACAddress(bytes: Array(bytes[(data + nameLength)..<(data + nameLength + addressLength)]))
            else { continue }
            let interface = nameLength > 0
                ? String(decoding: bytes[data..<(data + nameLength)], as: UTF8.self) : nil
            entries.append(ARPEntry(ip: ip, mac: mac, interface: interface))
        }
        return entries
    }

    /// The kernel pads each socket address to a multiple of four bytes.
    private static func roundUp(_ length: Int) -> Int {
        length > 0 ? 1 + ((length - 1) | 3) : 4
    }
}
