import Foundation

enum AgentPaths {
    static let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".config/logseq-reminders-native", isDirectory: true)

    static let config = root.appendingPathComponent("config.json")
    static let state = root.appendingPathComponent("state.json")
    static let log = root.appendingPathComponent("agent.log")

    static func ensure() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
}
