import Foundation

final class AgentLogger {
    private let url: URL
    private let queue = DispatchQueue(label: "com.alextsurko.logseq-reminders-native.logger")
    private let formatter = ISO8601DateFormatter()

    init(url: URL = AgentPaths.log) {
        self.url = url
        AgentPaths.ensure()
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
    }

    func log(_ message: String) {
        let line = "[\(formatter.string(from: Date()))] \(message)\n"
        queue.async {
            guard let data = line.data(using: .utf8) else { return }
            if let handle = try? FileHandle(forWritingTo: self.url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: self.url, options: .atomic)
            }
        }
    }

    func tail(_ lines: Int) -> String {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else { return "" }
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        return all.suffix(max(1, lines)).joined(separator: "\n")
    }
}
