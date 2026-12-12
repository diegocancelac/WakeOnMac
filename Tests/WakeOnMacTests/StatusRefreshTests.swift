// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import WakeCore
@testable import WakeOnMac

/// A checker that stays in its round until the test releases it.
private actor HeldChecker: StatusChecking {
    private(set) var calls = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var result: [Device.ID: DeviceStatus] = [:]

    func set(_ result: [Device.ID: DeviceStatus]) { self.result = result }

    func release() {
        waiting.forEach { $0.resume() }
        waiting = []
    }

    func check(_ devices: [Device]) async -> [Device.ID: DeviceStatus] {
        calls += 1
        await withCheckedContinuation { waiting.append($0) }
        return result
    }
}

private struct NoopSender: WakeSender {
    func wake(_ device: Device) async throws {}
}

@MainActor
final class StatusRefreshTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WakeOnMacTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel(checker: any StatusChecking) -> AppModel {
        AppModel(repository: DeviceRepository(fileURL: directory.appendingPathComponent("devices.json")),
                 sender: NoopSender(), statusChecker: checker)
    }

    private func eventually(_ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<200 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("condition not met in time", file: file, line: line)
    }

    func testDoesNotStartASecondRoundWhileOneIsRunning() async throws {
        let checker = HeldChecker()
        let model = makeModel(checker: checker)
        let device = Device(name: "PC", mac: try MACAddress(parsing: "02:11:22:33:44:55"), ip: IPv4Address(10, 0, 0, 2))
        try model.save(device)
        await checker.set([device.id: .online])

        let round = try XCTUnwrap(model.refreshStatus())
        XCTAssertTrue(model.isRefreshing)
        XCTAssertNil(model.refreshStatus(), "a second refresh while one runs is ignored")
        await eventually { await checker.calls == 1 }
        XCTAssertNil(model.refreshStatus())
        XCTAssertNil(model.status(of: device), "no status before the first round ends")

        await checker.release()
        await round.value
        XCTAssertFalse(model.isRefreshing)
        XCTAssertEqual(model.status(of: device), .online)
        let callsAfterFirstRound = await checker.calls
        XCTAssertEqual(callsAfterFirstRound, 1)

        // The last known status stays visible while the next round runs.
        await checker.set([device.id: .offline])
        let next = try XCTUnwrap(model.refreshStatus())
        XCTAssertEqual(model.status(of: device), .online)
        await eventually { await checker.calls == 2 }
        await checker.release()
        await next.value
        XCTAssertEqual(model.status(of: device), .offline)
    }

    func testDeviceWithoutIPIsUnknownAndNeedsNoRound() async throws {
        let checker = HeldChecker()
        let model = makeModel(checker: checker)
        let device = Device(name: "No IP", mac: try MACAddress(parsing: "02:11:22:33:44:55"))
        try model.save(device)
        XCTAssertEqual(model.status(of: device), .unknown)
        XCTAssertNil(model.refreshStatus(), "nothing to check")
        let calls = await checker.calls
        XCTAssertEqual(calls, 0)
    }

    func testChangingTheIPForgetsTheOldStatus() async throws {
        let checker = HeldChecker()
        let model = makeModel(checker: checker)
        var device = Device(name: "PC", mac: try MACAddress(parsing: "02:11:22:33:44:55"), ip: IPv4Address(10, 0, 0, 2))
        try model.save(device)
        await checker.set([device.id: .online])
        let round = try XCTUnwrap(model.refreshStatus())
        await eventually { await checker.calls == 1 }
        await checker.release()
        await round.value
        XCTAssertEqual(model.status(of: device), .online)

        device.ip = IPv4Address(10, 0, 0, 3)
        try model.save(device)
        XCTAssertNil(model.status(of: device))
    }
}

/// Checks that the observer fires every time its window is shown again,
/// which is what refreshes the status on each opening of the panel.
@MainActor
final class PanelOpenObserverTests: XCTestCase {
    func testFiresOnEveryOpening() throws {
        var openings = 0
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Color.clear.background(PanelOpenObserver { openings += 1 }))
        defer { window.orderOut(nil) }

        NSApp.activate(ignoringOtherApps: true)
        for opening in 1...3 {
            let before = openings
            window.makeKeyAndOrderFront(nil)
            settle()
            XCTAssertGreaterThan(openings, before, "opening \(opening) was not noticed")
            window.orderOut(nil)
            settle()
        }
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }
}
