// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import XCTest
import WakeCore
@testable import WakeOnMac

private struct FixedScanner: SubnetScanning {
    let result: ScanResult
    func scan() async -> ScanResult { result }
}

private struct NoopSender: WakeSender {
    func wake(_ device: Device) async throws {}
}

@MainActor
final class DiscoveryWindowTests: XCTestCase {
    private var directory: URL!
    private var model: AppModel!
    private let lan = IPv4Subnet(address: IPv4Address(192, 168, 1, 37), prefixLength: 24)!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WakeOnMacTests-\(UUID().uuidString)", isDirectory: true)
        let found = [
            DiscoveredDevice(ip: IPv4Address(192, 168, 1, 20), mac: MACAddress("00:1A:2B:3C:4D:5E"),
                             hostname: "nas.local.", subnet: lan),
            DiscoveredDevice(ip: IPv4Address(192, 168, 1, 30), mac: nil, hostname: nil, subnet: lan),
        ]
        model = AppModel(repository: DeviceRepository(fileURL: directory.appendingPathComponent("devices.json")),
                         sender: NoopSender(),
                         scanner: FixedScanner(result: ScanResult(subnets: [lan], devices: found)))
    }

    override func tearDown() async throws {
        model.windows.close(id: .discovery)
        model.windows.close(id: .editor)
        model = nil
        try? FileManager.default.removeItem(at: directory)
    }

    func testWindowListsTheDevicesFound() async throws {
        model.showDiscovery()
        for _ in 0..<200 where !model.discovery.hasScanned {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(model.discovery.hasScanned)
        let window = try XCTUnwrap(model.windows.window(for: .discovery))
        settle(window)

        let content = try XCTUnwrap(window.contentView)
        XCTAssertGreaterThanOrEqual(content.frame.height, 300, "window frame \(window.frame)")
        let tables = descendants(of: content).compactMap { $0 as? NSTableView }
        let table = try XCTUnwrap(tables.first, "no list in the window")
        XCTAssertEqual(table.numberOfRows, 2)
        let visible = table.convert(table.visibleRect, to: content).intersection(content.bounds)
        XCTAssertGreaterThan(visible.height, 50, "the list is not visible")
    }

    func testAddPrefillsTheEditor() throws {
        let found = DiscoveredDevice(ip: IPv4Address(192, 168, 1, 20), mac: MACAddress("00:1A:2B:3C:4D:5E"),
                                     hostname: "nas.local.", subnet: lan)
        model.showEditor(prefill: found.draft)
        let window = try XCTUnwrap(model.windows.window(for: .editor))
        settle(window)
        let values = Set(descendants(of: try XCTUnwrap(window.contentView))
            .compactMap { $0 as? NSTextField }.filter(\.isEditable).map(\.stringValue))
        for expected in ["nas", "00:1A:2B:3C:4D:5E", "192.168.1.20", "192.168.1.255", "9"] {
            XCTAssertTrue(values.contains(expected), "missing \(expected) in \(values)")
        }
    }

    func testRowLabels() throws {
        let mac = try MACAddress(parsing: "00:1A:2B:3C:4D:5E")
        let named = DiscoveredDevice(ip: IPv4Address(192, 168, 1, 20), mac: mac, hostname: "nas.local.", subnet: lan)
        let unnamed = DiscoveredDevice(ip: IPv4Address(192, 168, 1, 21), mac: mac, hostname: nil, subnet: lan)
        let noMAC = DiscoveredDevice(ip: IPv4Address(192, 168, 1, 30), mac: nil, hostname: nil, subnet: lan)

        XCTAssertEqual(DiscoveryRowLabels(device: named, saved: nil),
                       .init(title: "nas", subtitle: "192.168.1.20  ·  00:1A:2B:3C:4D:5E"))
        XCTAssertEqual(DiscoveryRowLabels(device: unnamed, saved: nil),
                       .init(title: "192.168.1.21", subtitle: "00:1A:2B:3C:4D:5E"), "the IP is not repeated")
        XCTAssertEqual(DiscoveryRowLabels(device: noMAC, saved: nil),
                       .init(title: "192.168.1.30", subtitle: "MAC address unknown"))

        let saved = Device(name: "Living room NAS", mac: mac)
        XCTAssertEqual(named.savedMatch(in: [saved]), saved, "matched by MAC")
        XCTAssertEqual(DiscoveryRowLabels(device: unnamed, saved: saved),
                       .init(title: "Living room NAS", subtitle: "192.168.1.21  ·  00:1A:2B:3C:4D:5E"))
        let byIP = Device(name: "Printer", mac: try MACAddress(parsing: "02:00:00:00:00:01"), ip: IPv4Address(192, 168, 1, 30))
        XCTAssertEqual(noMAC.savedMatch(in: [saved, byIP]), byIP, "matched by IP when the MAC is unknown")
    }

    func testIgnoresASecondSearchWhileOneRuns() async throws {
        let first = try XCTUnwrap(model.discovery.scan())
        XCTAssertNil(model.discovery.scan())
        await first.value
        XCTAssertEqual(model.discovery.devices.count, 2)
        XCTAssertNotNil(model.discovery.scan())
    }

    private func settle(_ window: NSWindow) {
        for _ in 0..<5 {
            window.contentView?.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants)
    }
}

/// Reads the real ARP table of the machine running the tests.
final class ARPTableTests: XCTestCase {
    func testKernelTableMatchesArpCommand() throws {
        // Sending anything off the local network makes the kernel resolve
        // the router's MAC address, so the table has at least one entry.
        try? UDPWakeSender.send(Data([0]), to: IPv4Address(192, 0, 2, 1), port: 9)
        Thread.sleep(forTimeInterval: 0.3)
        guard !ARPTable.fromArpCommand().isEmpty else {
            throw XCTSkip("the ARP table of this machine is empty, nothing to compare")
        }

        // The table can change between the two reads; try a few times.
        var lastDifference = ""
        for _ in 0..<3 {
            let kernel = try XCTUnwrap(ARPTable.fromKernel(), "sysctl failed")
            let command = ARPTable.fromArpCommand()
            XCTAssertFalse(kernel.isEmpty, "sysctl returned no entries")
            let kernelPairs = Set(kernel.map { "\($0.ip) \($0.mac)" })
            let commandPairs = Set(command.map { "\($0.ip) \($0.mac)" })
            if kernelPairs == commandPairs { return }
            lastDifference = "sysctl: \(kernelPairs.sorted()), arp -an: \(commandPairs.sorted())"
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTFail("the two readings differ: \(lastDifference)")
    }
}
