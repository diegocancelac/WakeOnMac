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
