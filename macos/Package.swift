// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LogseqRemindersAgent",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LogseqRemindersAgent", targets: ["LogseqRemindersAgent"])
    ],
    targets: [
        .executableTarget(
            name: "LogseqRemindersAgent",
            path: "Sources/LogseqRemindersAgent"
        )
    ]
)
