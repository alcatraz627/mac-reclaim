// swift-tools-version: 5.9
import PackageDescription

// Space: an ordinary window app over `zreclaim home`. The command owns every fact and every
// deletion; this package only draws it. `build.sh` wraps the binary into Space.app. There is no
// XCTest target because that needs full Xcode: `Space --self-test` runs the checks.
let package = Package(
    name: "Space",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Space", targets: ["Space"])],
    targets: [
        // A copy of the claude-mac-kit sources (Vendor/ClaudeMacKit/VENDORED.md). Never edit it here.
        .target(name: "ClaudeMacKit", path: "Vendor/ClaudeMacKit", exclude: ["VENDORED.md"]),
        .executableTarget(name: "Space", dependencies: ["ClaudeMacKit"], path: "Sources/Space",
                          linkerSettings: [.linkedFramework("QuickLookUI")]),
    ]
)
