// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import WakeCore

final class DeviceDraftTests: XCTestCase {
    private func validDraft() -> DeviceDraft {
        DeviceDraft(name: " Office PC ", mac: "00-1a-2b-3c-4d-5e", ip: "192.168.1.20",
                    broadcast: "192.168.1.255", wakePort: "9", statusPort: "3389")
    }

    func testValidDraftBuildsNormalizedDevice() throws {
        let id = UUID()
        let device = try validDraft().validate(id: id).get()
        XCTAssertEqual(device.id, id)
        XCTAssertEqual(device.name, "Office PC")
        XCTAssertEqual(device.mac.description, "00:1A:2B:3C:4D:5E")
        XCTAssertEqual(device.ip, IPv4Address(192, 168, 1, 20))
        XCTAssertEqual(device.broadcast, IPv4Address(192, 168, 1, 255))
        XCTAssertEqual(device.wakePort, 9)
        XCTAssertEqual(device.statusPort, 3389)
        XCTAssertTrue(validDraft().validationErrors().isEmpty)
    }

    func testOptionalFieldsAndDefaults() throws {
        let draft = DeviceDraft(name: "NAS", mac: "02:11:22:33:44:55")
        let device = try draft.validate().get()
        XCTAssertNil(device.ip)
        XCTAssertEqual(device.broadcast, .limitedBroadcast)
        XCTAssertEqual(device.wakePort, 9)
        XCTAssertNil(device.statusPort)
    }

    func testReportsEveryError() {
        let draft = DeviceDraft(name: "  ", mac: "01:00:5E:00:00:FB", ip: "300.1.1.1",
                                broadcast: "nope", wakePort: "0", statusPort: "70000")
        XCTAssertEqual(draft.validationErrors(), [
            .emptyName, .invalidMAC(.multicast), .invalidIP, .invalidBroadcast, .invalidWakePort, .invalidStatusPort,
        ])
    }

    func testBroadcastMustNotBeTheDeviceIP() {
        var draft = validDraft()
        draft.broadcast = draft.ip
        XCTAssertEqual(draft.validationErrors(), [.broadcastIsDeviceIP])
    }

    func testRejectsSpecialDeviceIPs() {
        for ip in ["0.0.0.0", "255.255.255.255", "224.0.0.1"] {
            var draft = validDraft()
            draft.ip = ip
            XCTAssertTrue(draft.validationErrors().contains(.invalidIP), ip)
        }
        var draft = validDraft()
        draft.broadcast = "0.0.0.0"
        XCTAssertEqual(draft.validationErrors(), [.invalidBroadcast])
    }

    func testRejectsMalformedPorts() {
        for port in ["", "-1", "+9", "9a", "65536"] {
            var draft = validDraft()
            draft.wakePort = port
            XCTAssertEqual(draft.validationErrors(), [.invalidWakePort], port)
        }
        var draft = validDraft()
        draft.wakePort = "65535"
        XCTAssertTrue(draft.validationErrors().isEmpty)
    }

    func testRoundTripFromDevice() throws {
        let device = try validDraft().validate().get()
        XCTAssertEqual(try DeviceDraft(device).validate(id: device.id).get(), device)
    }
}

final class DeviceRepositoryTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WakeCoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func repository() -> DeviceRepository {
        DeviceRepository(fileURL: directory.appendingPathComponent("nested/devices.json"))
    }

    func testMissingFileLoadsEmptyList() throws {
        XCTAssertEqual(try repository().load(), [])
    }

    func testSaveCreatesFolderAndRoundTrips() throws {
        let devices = [
            Device(name: "Office PC", mac: MACAddress("00:1A:2B:3C:4D:5E")!, ip: IPv4Address(192, 168, 1, 20),
                   broadcast: IPv4Address(192, 168, 1, 255), statusPort: 3389),
            Device(name: "NAS", mac: MACAddress("02:11:22:33:44:55")!),
        ]
        try repository().save(devices)
        XCTAssertEqual(try repository().load(), devices)

        try repository().save([devices[1]])
        XCTAssertEqual(try repository().load(), [devices[1]])
    }

    func testFileFormat() throws {
        let id = try XCTUnwrap(UUID(uuidString: "6F1C1D52-7A3A-4C47-9D0B-3E0F2C9B8A11"))
        try repository().save([Device(id: id, name: "NAS", mac: MACAddress("02:11:22:33:44:55")!,
                                      ip: IPv4Address(10, 0, 0, 2))])
        let json = try String(contentsOf: repository().fileURL, encoding: .utf8)
        for fragment in [#""version" : 1"#, #""mac" : "02:11:22:33:44:55""#, #""ip" : "10.0.0.2""#,
                         #""broadcast" : "255.255.255.255""#, #""wakePort" : 9"#, #""name" : "NAS""#] {
            XCTAssertTrue(json.contains(fragment), "missing \(fragment) in \(json)")
        }
    }

    func testDecodesMinimalEntryWithDefaults() throws {
        let json = #"{"version":1,"devices":[{"id":"6F1C1D52-7A3A-4C47-9D0B-3E0F2C9B8A11","name":"PC","mac":"0:1a:2b:3c:4d:5e"}]}"#
        try FileManager.default.createDirectory(at: repository().fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(json.utf8).write(to: repository().fileURL)
        let device = try XCTUnwrap(repository().load().first)
        XCTAssertEqual(device.mac.description, "00:1A:2B:3C:4D:5E")
        XCTAssertNil(device.ip)
        XCTAssertEqual(device.broadcast, .limitedBroadcast)
        XCTAssertEqual(device.wakePort, 9)
    }

    func testRejectsNewerFileVersion() throws {
        try FileManager.default.createDirectory(at: repository().fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try Data(#"{"version":2,"devices":[]}"#.utf8).write(to: repository().fileURL)
        XCTAssertThrowsError(try repository().load()) {
            XCTAssertEqual($0 as? DeviceRepository.RepositoryError, .unsupportedVersion(2))
        }
    }

    func testDefaultLocationIsApplicationSupport() throws {
        let url = try DeviceRepository.defaultFileURL()
        XCTAssertEqual(url.lastPathComponent, "devices.json")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, "WakeOnMac")
    }
}
