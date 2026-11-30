// swift-tools-version: 6.1
// Lets Xcode open the project (File ▸ Open… ▸ LiteVUE/Package.swift) for indexing, debugging and previews,
// and `swift build` compile it. Releases are built with build_app.sh, which also makes the .app bundle.

import PackageDescription

let package = Package(
    name: "LiteVUE",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "LiteVUE",
            path: "Sources",
            swiftSettings: [.swiftLanguageMode(.v5)]  // same language mode build_app.sh's swiftc uses
        ),
    ]
)
