// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EarsideCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "EarsideCore", targets: ["EarsideCore"])],
    targets: [
        .target(name: "EarsideCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "EarsideCoreTests", dependencies: ["EarsideCore"]),
    ]
)
