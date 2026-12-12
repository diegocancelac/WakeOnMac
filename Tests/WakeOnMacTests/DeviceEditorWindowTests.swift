// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import XCTest
import WakeCore
@testable import WakeOnMac

/// Opens the editor through the same path as the app and checks that the
/// window really shows its fields, since an empty window compiles and
/// passes every other test.
@MainActor
final class DeviceEditorWindowTests: XCTestCase {
    private var directory: URL!
    private var model: AppModel!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WakeOnMacTests-\(UUID().uuidString)", isDirectory: true)
        model = AppModel(repository: DeviceRepository(fileURL: directory.appendingPathComponent("devices.json")),
                         sender: NoopSender())
    }

    override func tearDown() async throws {
        model.windows.close(id: .editor)
        model = nil
        try? FileManager.default.removeItem(at: directory)
    }

    func testAddEditorShowsEveryField() throws {
        model.showEditor()
        let window = try XCTUnwrap(model.windows.window(for: .editor))
        let fields = visibleTextFields(in: window)
        XCTAssertGreaterThanOrEqual(window.contentLayoutRect.height, 300, diagnostics(window))
        XCTAssertGreaterThanOrEqual(fields.count, 6, diagnostics(window))
    }

    func testEditEditorShowsDeviceValues() throws {
        let device = Device(name: "Office PC", mac: try MACAddress(parsing: "00:1A:2B:3C:4D:5E"),
                            ip: IPv4Address(192, 168, 1, 20), broadcast: IPv4Address(192, 168, 1, 255),
                            statusPort: 3389)
        try model.save(device)
        model.showEditor(for: device)
        let window = try XCTUnwrap(model.windows.window(for: .editor))
        let values = Set(visibleTextFields(in: window).map(\.stringValue))
        XCTAssertGreaterThanOrEqual(window.contentLayoutRect.height, 300, diagnostics(window))
        for expected in ["Office PC", "00:1A:2B:3C:4D:5E", "192.168.1.20", "192.168.1.255", "9", "3389"] {
            XCTAssertTrue(values.contains(expected), "missing \(expected); visible values: \(values). \(diagnostics(window))")
        }
    }

    func testEditorCanBeOpenedAgainAfterClosing() throws {
        model.showEditor()
        model.windows.close(id: .editor)
        model.showEditor()
        let window = try XCTUnwrap(model.windows.window(for: .editor))
        XCTAssertGreaterThanOrEqual(visibleTextFields(in: window).count, 6, diagnostics(window))
    }

    // MARK: Helpers

    /// Editable text fields with a usable size inside the window's content.
    private func visibleTextFields(in window: NSWindow) -> [NSTextField] {
        settle(window)
        guard let content = window.contentView else { return [] }
        return descendants(of: content).compactMap { $0 as? NSTextField }.filter { field in
            guard field.isEditable, !field.isHiddenOrHasHiddenAncestor else { return false }
            let frame = field.convert(field.bounds, to: content).intersection(content.bounds)
            return frame.width >= 40 && frame.height >= 10
        }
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

    private func diagnostics(_ window: NSWindow) -> String {
        let content = window.contentView
        let classes = content.map { Set(descendants(of: $0).map { String(describing: type(of: $0)) }).sorted() } ?? []
        return "window frame \(window.frame), content \(content?.frame ?? .zero), "
            + "fitting \(content?.fittingSize ?? .zero), views \(classes)"
    }
}

private struct NoopSender: WakeSender {
    func wake(_ device: Device) async throws {}
}
