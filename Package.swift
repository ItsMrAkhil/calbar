// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Calbar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Calbar", path: "Sources/Calbar"),
        .testTarget(name: "CalbarTests", dependencies: ["Calbar"], path: "Tests/CalbarTests"),
    ]
)
