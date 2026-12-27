// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AlpineGlide",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: finger tracking, ski controls, motion. No UI, so it can be tested anywhere.
        .target(name: "SkiInput"),
        .executableTarget(name: "AlpineGlide", dependencies: ["SkiInput"],
                          resources: [.copy("Resources/Shaders.metal")]),
        // Command Line Tools ship without XCTest, so tests are a plain executable.
        .executableTarget(name: "SelfTest", dependencies: ["SkiInput"]),
    ]
)
