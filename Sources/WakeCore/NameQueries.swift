// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A reverse lookup (PTR) sent as a unicast mDNS query to a host's port
/// 5353 (RFC 6762, section 5.5). Macs, Linux with Avahi and recent Windows
/// answer it with their `.local` name, also when no DNS server knows them.
public enum MDNSReverseQuery {
    public static let port: UInt16 = 5353

    /// `20.1.168.192.in-addr.arpa`
    public static func reverseName(for address: IPv4Address) -> String {
        address.octets.reversed().map(String.init).joined(separator: ".") + ".in-addr.arpa"
    }

    public static func query(for address: IPv4Address, id: UInt16) -> [UInt8] {
        var message = DNSMessage.header(id: id, questions: 1)
        message += DNSMessage.encode(name: reverseName(for: address))
        message += [0x00, 0x0C, 0x00, 0x01]  // type PTR, class IN
        return message
    }

    /// The first PTR answer, without the trailing dot.
    public static func parseResponse(_ bytes: [UInt8]) -> String? {
        DNSMessage.firstAnswer(in: bytes, type: 0x000C) { rdataStart, _ in
            DNSMessage.decodeName(in: bytes, at: rdataStart)?.name
        }
    }
}

/// A NetBIOS node status request (RFC 1002, section 4.2.17) to UDP port
/// 137. Windows answers it with its computer name.
public enum NetBIOSNodeStatus {
    public static let port: UInt16 = 137

    public static func request(id: UInt16) -> [UInt8] {
        var message = DNSMessage.header(id: id, questions: 1)
        // The wildcard name "*" padded with zeros to 16 bytes, in the
        // first-level encoding: each nibble becomes a letter from "A".
        let name: [UInt8] = [UInt8(ascii: "*")] + [UInt8](repeating: 0, count: 15)
        message.append(32)
        for byte in name {
            message.append(UInt8(ascii: "A") + (byte >> 4))
            message.append(UInt8(ascii: "A") + (byte & 0x0F))
        }
        message.append(0)
        message += [0x00, 0x21, 0x00, 0x01]  // type NBSTAT, class IN
        return message
    }

    /// The computer name: the first unique name with suffix 0x00
    /// (workstation service), or else the first unique name.
    public static func parseResponse(_ bytes: [UInt8]) -> String? {
        DNSMessage.firstAnswer(in: bytes, type: 0x0021) { start, length in
            guard length >= 1 else { return nil }
            let count = Int(bytes[start])
            var unique: [(name: String, suffix: UInt8)] = []
            for index in 0..<count {
                let entry = start + 1 + index * 18
                guard entry + 18 <= start + length else { break }
                let flags = UInt16(bytes[entry + 16]) << 8 | UInt16(bytes[entry + 17])
                guard flags & 0x8000 == 0 else { continue }  // group name
                let raw = bytes[entry..<(entry + 15)]
                let name = String(decoding: raw, as: UTF8.self)
                    .trimmingCharacters(in: CharacterSet(charactersIn: " \0"))
                if !name.isEmpty { unique.append((name, bytes[entry + 15])) }
            }
            return (unique.first { $0.suffix == 0x00 } ?? unique.first)?.name
        }
    }
}

/// The parts of the DNS wire format shared by mDNS and NetBIOS.
enum DNSMessage {
    static func header(id: UInt16, questions: UInt16) -> [UInt8] {
        [UInt8(id >> 8), UInt8(id & 0xFF), 0, 0,
         UInt8(questions >> 8), UInt8(questions & 0xFF), 0, 0, 0, 0, 0, 0]
    }

    static func encode(name: String) -> [UInt8] {
        var bytes: [UInt8] = []
        for label in name.split(separator: ".") {
            let utf8 = Array(label.utf8.prefix(63))
            bytes.append(UInt8(utf8.count))
            bytes += utf8
        }
        bytes.append(0)
        return bytes
    }

    /// Decodes a possibly compressed name. Returns the name and the offset
    /// just after it at its original position.
    static func decodeName(in bytes: [UInt8], at start: Int) -> (name: String, end: Int)? {
        var labels: [String] = []
        var offset = start
        var end: Int?
        var jumps = 0
        while true {
            guard offset < bytes.count else { return nil }
            let length = Int(bytes[offset])
            if length == 0 {
                offset += 1
                break
            }
            if length & 0xC0 == 0xC0 {
                guard offset + 1 < bytes.count, jumps < 16 else { return nil }
                if end == nil { end = offset + 2 }
                offset = (length & 0x3F) << 8 | Int(bytes[offset + 1])
                jumps += 1
                continue
            }
            guard length & 0xC0 == 0, offset + 1 + length <= bytes.count else { return nil }
            labels.append(String(decoding: bytes[(offset + 1)..<(offset + 1 + length)], as: UTF8.self))
            offset += 1 + length
        }
        return (labels.joined(separator: "."), end ?? offset)
    }

    /// Skips the questions and calls `read` with the data of the first
    /// answer of `type`, until it returns a value.
    static func firstAnswer(in bytes: [UInt8], type wanted: UInt16,
                            read: (_ dataStart: Int, _ dataLength: Int) -> String?) -> String? {
        guard bytes.count >= 12, bytes[2] & 0x80 != 0 else { return nil }  // must be a response
        let questions = Int(bytes[4]) << 8 | Int(bytes[5])
        let answers = Int(bytes[6]) << 8 | Int(bytes[7])
        var offset = 12
        for _ in 0..<questions {
            guard let name = decodeName(in: bytes, at: offset) else { return nil }
            offset = name.end + 4
        }
        for _ in 0..<answers {
            guard let name = decodeName(in: bytes, at: offset), name.end + 10 <= bytes.count else { return nil }
            let header = name.end
            let type = UInt16(bytes[header]) << 8 | UInt16(bytes[header + 1])
            let length = Int(bytes[header + 8]) << 8 | Int(bytes[header + 9])
            let dataStart = header + 10
            guard dataStart + length <= bytes.count else { return nil }
            if type == wanted, let value = read(dataStart, length), !value.isEmpty {
                return value
            }
            offset = dataStart + length
        }
        return nil
    }
}
