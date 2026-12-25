// swift-tools-version: 5.9
import PackageDescription

// mac-reclaim: an ordinary window app over `zreclaim home`. The command owns every fact and every
// deletion; this package only draws it. `build.sh` wraps the binary into mac-reclaim.app. There is no
// XCTest target because that needs full Xcode: `mac-reclaim --self-test` runs the checks.
let package = Package(
    name: "mac-reclaim",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "mac-reclaim", targets: ["mac-reclaim"])],
    targets: [
        // A copy of the claude-mac-kit sources (Vendor/ClaudeMacKit/VENDORED.md). Never edit it here.
        .target(name: "ClaudeMacKit", path: "Vendor/ClaudeMacKit", exclude: ["VENDORED.md"]),
        .executableTarget(name: "mac-reclaim", dependencies: ["ClaudeMacKit"], path: "Sources/mac-reclaim",
                          linkerSettings: [.linkedFramework("QuickLookUI")]),
    ]
)
