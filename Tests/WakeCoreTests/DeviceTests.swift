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

    private let localSubnets = [
        IPv4Subnet(address: IPv4Address(192, 168, 1, 37), prefixLength: 24)!,
        IPv4Subnet(address: IPv4Address(10, 0, 0, 5), prefixLength: 16)!,
    ]

    func testFillsBroadcastWhenAddingADevice() {
        var draft = DeviceDraft(name: "PC", mac: "00:1A:2B:3C:4D:5E", ip: "192.168.1.20")
        XCTAssertEqual(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil), "192.168.1.255")
        XCTAssertEqual(draft.broadcast, "192.168.1.255")
    }

    func testFillsBroadcastWhenEditingADeviceWithTheDefaultBroadcast() throws {
        let device = Device(name: "PC", mac: try MACAddress(parsing: "00:1A:2B:3C:4D:5E"))
        var draft = DeviceDraft(device)
        XCTAssertEqual(draft.broadcast, "255.255.255.255")

        draft.ip = "10.0.42.7"
        XCTAssertEqual(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil), "10.0.255.255")
        XCTAssertEqual(draft.broadcast, "10.0.255.255")
    }

    func testKeepsFollowingTheIPAfterFillingIn() {
        var draft = DeviceDraft(name: "PC", mac: "00:1A:2B:3C:4D:5E", ip: "192.168.1.20")
        let first = draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil)
        draft.ip = "10.0.0.9"
        XCTAssertEqual(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: first), "10.0.255.255")
    }

    func testNeverOverwritesABroadcastSetByHand() throws {
        var device = Device(name: "PC", mac: try MACAddress(parsing: "00:1A:2B:3C:4D:5E"),
                            ip: IPv4Address(192, 168, 1, 20), broadcast: IPv4Address(192, 168, 1, 127))
        var draft = DeviceDraft(device)
        draft.ip = "192.168.1.21"
        XCTAssertNil(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil))
        XCTAssertEqual(draft.broadcast, "192.168.1.127")

        // Typed by hand after a suggestion: no longer the suggestion, so kept.
        device.broadcast = .limitedBroadcast
        draft = DeviceDraft(device)
        draft.ip = "192.168.1.22"
        let suggestion = draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil)
        draft.broadcast = "192.168.1.63"
        draft.ip = "10.0.0.9"
        XCTAssertNil(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: suggestion))
        XCTAssertEqual(draft.broadcast, "192.168.1.63")
    }

    func testLeavesBroadcastAloneWithoutALocalSubnetOrValidIP() {
        var draft = DeviceDraft(name: "PC", mac: "00:1A:2B:3C:4D:5E", ip: "172.16.0.4", broadcast: "255.255.255.255")
        XCTAssertNil(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil))
        XCTAssertEqual(draft.broadcast, "255.255.255.255")
        draft.ip = "192.168.1."
        XCTAssertNil(draft.fillBroadcastFromIP(localSubnets: localSubnets, lastSuggestion: nil))
        XCTAssertEqual(draft.broadcast, "255.255.255.255")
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

final class DeviceLibraryTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL { directory.appendingPathComponent("devices.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WakeCoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func library() -> DeviceLibrary {
        DeviceLibrary(repository: DeviceRepository(fileURL: fileURL))
    }

    private func sampleDevice(_ name: String = "NAS") -> Device {
        Device(name: name, mac: MACAddress("02:11:22:33:44:55")!)
    }

    /// Every change must be refused and the file must keep its exact bytes.
    private func assertReadOnly(_ library: inout DeviceLibrary, original: Data,
                                file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertTrue(library.isReadOnly, file: file, line: line)
        XCTAssertEqual(library.devices, [], file: file, line: line)
        XCTAssertThrowsError(try library.upsert(sampleDevice()), file: file, line: line) {
            guard case .readOnly = $0 as? DeviceLibraryError else {
                return XCTFail("unexpected error \($0)", file: file, line: line)
            }
        }
        XCTAssertThrowsError(try library.remove(id: UUID()), file: file, line: line)
        XCTAssertEqual(try Data(contentsOf: fileURL), original, file: file, line: line)
    }

    func testMissingFileIsWritable() throws {
        var library = library()
        XCTAssertFalse(library.isReadOnly)
        XCTAssertNil(library.loadFailure)
        try library.upsert(sampleDevice())
        XCTAssertEqual(try DeviceRepository(fileURL: fileURL).load(), library.devices)
    }

    func testCorruptedFileIsNeverOverwritten() throws {
        let original = Data("{ this is not json".utf8)
        try original.write(to: fileURL)
        var library = library()
        guard case .corrupted = library.loadFailure else { return XCTFail("\(String(describing: library.loadFailure))") }
        try assertReadOnly(&library, original: original)
    }

    func testEmptyFileIsTreatedAsCorrupted() throws {
        try Data().write(to: fileURL)
        var library = library()
        guard case .corrupted = library.loadFailure else { return XCTFail("\(String(describing: library.loadFailure))") }
        try assertReadOnly(&library, original: Data())
    }

    func testInvalidDeviceEntryIsTreatedAsCorrupted() throws {
        let original = Data(#"{"version":1,"devices":[{"id":"6F1C1D52-7A3A-4C47-9D0B-3E0F2C9B8A11","name":"PC","mac":"01:00:5E:00:00:FB"}]}"#.utf8)
        try original.write(to: fileURL)
        var library = library()
        guard case .corrupted = library.loadFailure else { return XCTFail("\(String(describing: library.loadFailure))") }
        try assertReadOnly(&library, original: original)
    }

    func testNewerVersionIsNeverOverwritten() throws {
        let original = Data(#"{"version":2,"devices":[{"futureField":true}]}"#.utf8)
        try original.write(to: fileURL)
        var library = library()
        XCTAssertEqual(library.loadFailure, .unsupportedVersion(2))
        try assertReadOnly(&library, original: original)
    }

    func testReloadAfterRepairMakesItWritable() throws {
        try Data("garbage".utf8).write(to: fileURL)
        var library = library()
        XCTAssertTrue(library.isReadOnly)

        try DeviceRepository(fileURL: fileURL).save([sampleDevice("Repaired")])
        library.reload()
        XCTAssertFalse(library.isReadOnly)
        XCTAssertEqual(library.devices.map(\.name), ["Repaired"])
        try library.upsert(sampleDevice("Second"))
        XCTAssertEqual(try DeviceRepository(fileURL: fileURL).load().map(\.name), ["Repaired", "Second"])
    }

    func testUpsertReplacesByIDAndKeepsOrder() throws {
        var library = library()
        let first = sampleDevice("First")
        let second = sampleDevice("Second")
        try library.upsert(first)
        try library.upsert(second)
        var renamed = first
        renamed.name = "Renamed"
        try library.upsert(renamed)
        XCTAssertEqual(library.devices.map(\.name), ["Renamed", "Second"])
        XCTAssertEqual(try DeviceRepository(fileURL: fileURL).load(), library.devices)
    }

    func testRemoveDeletesOnlyThatDevice() throws {
        var library = library()
        let first = sampleDevice("First")
        let second = sampleDevice("Second")
        try library.upsert(first)
        try library.upsert(second)
        try library.remove(id: first.id)
        XCTAssertEqual(library.devices, [second])
        XCTAssertEqual(try DeviceRepository(fileURL: fileURL).load(), [second])
    }
}
