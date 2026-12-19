// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WorkspaceLogic", platforms: [.macOS(.v15)],
    targets: [
        .target(name: "ReviewCore", path: "Core"),
        .testTarget(name: "ReviewTests", dependencies: ["ReviewCore"], path: "Tests"),
    ], swiftLanguageModes: [.v5])
