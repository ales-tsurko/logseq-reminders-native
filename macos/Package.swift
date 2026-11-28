// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LogseqRemindersAgent",
    // Deployment target. Only macOS 27.2.1 has been tested so far.
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LogseqRemindersAgent", targets: ["LogseqRemindersAgent"])
    ],
    targets: [
        .executableTarget(
            name: "LogseqRemindersAgent",
            path: "Sources/LogseqRemindersAgent"
        ),
        .testTarget(
            name: "LogseqRemindersAgentTests",
            dependencies: ["LogseqRemindersAgent"],
            path: "Tests/LogseqRemindersAgentTests"
        )
    ]
)
