// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Calbar",
    platforms: [.macOS(.v13)],
    dependencies: [
        // Installs updates to the GitHub download (Updater.swift), as in Link Director.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0"),
    ],
    targets: [
        .executableTarget(name: "Calbar", dependencies: [.product(name: "Sparkle", package: "Sparkle")], path: "Sources/Calbar"),
        .testTarget(name: "CalbarTests", dependencies: ["Calbar"], path: "Tests/CalbarTests"),
    ]
)
