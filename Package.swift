// swift-tools-version: 5.9
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "WakeOnMac",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "WakeCore", targets: ["WakeCore"]),
    ],
    targets: [
        .target(name: "WakeCore"),
        .testTarget(name: "WakeCoreTests", dependencies: ["WakeCore"]),
    ]
)

// The menu bar app needs AppKit and SwiftUI, so it is only added on macOS.
// This keeps `swift test` working on Linux for WakeCore.
#if os(macOS)
package.products.append(.executable(name: "WakeOnMac", targets: ["WakeOnMac"]))
package.targets.append(contentsOf: [
    .executableTarget(name: "WakeOnMac", dependencies: ["WakeCore"]),
    .testTarget(name: "WakeOnMacTests", dependencies: ["WakeOnMac", "WakeCore"]),
])
#endif
