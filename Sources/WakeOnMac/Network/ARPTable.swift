// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import WakeCore

enum ARPTable {
    /// The resolved entries of the system ARP table: from the kernel
    /// through `sysctl`, or from `arp -an` if that fails or comes back empty.
    static func entries() -> [ARPEntry] {
        if let entries = fromKernel(), !entries.isEmpty {
            return entries
        }
        return fromArpCommand()
    }

    static func fromKernel() -> [ARPEntry]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RTF_LLINFO]
        // The table can grow between asking for its size and reading it.
        for _ in 0..<3 {
            var size = 0
            guard sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0 else { return nil }
            guard size > 0 else { return [] }
            size += size / 4
            var buffer = [UInt8](repeating: 0, count: size)
            if sysctl(&mib, u_int(mib.count), &buffer, &size, nil, 0) == 0 {
                return ARPTableParser.parse(routingMessages: Array(buffer[0..<size]),
                                            headerSize: MemoryLayout<rt_msghdr>.size)
            }
            guard errno == ENOMEM else { return nil }
        }
        return nil
    }

    static func fromArpCommand() -> [ARPEntry] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        process.arguments = ["-an"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ARPTableParser.parse(arpOutput: String(decoding: data, as: UTF8.self))
    }
}
