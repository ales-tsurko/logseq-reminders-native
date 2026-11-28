import Foundation

struct LogseqError: Error, LocalizedError, Sendable {
    let message: String
    var errorDescription: String? { message }
}

final class LogseqClient {
    let graph: String
    let cliPath: String
    private let logger: AgentLogger

    init(graph: String, cliPath: String, logger: AgentLogger) {
        self.graph = graph
        self.cliPath = cliPath
        self.logger = logger
    }

    static func resolveCLIPath(configured: String, logger: AgentLogger) -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        if !configured.isEmpty { candidates.append(configured) }
        candidates.append(contentsOf: [
            fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/logseq").path,
            "/opt/homebrew/bin/logseq",
            "/usr/local/bin/logseq",
            "/usr/bin/logseq"
        ])
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["which", "logseq"]
        var env = ProcessInfo.processInfo.environment
        let home = fm.homeDirectoryForCurrentUser.path
        env["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if !path.isEmpty { return path }
            }
        } catch {
            logger.log("CLI lookup failed: \(error.localizedDescription)")
        }
        return nil
    }

    static func detectGraph(cliPath: String, logger: AgentLogger) -> String {
        // Prefer the most recently updated graph from ~/.logseq/graphs.edn.
        let graphsFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".logseq/graphs.edn")
        if let text = try? String(contentsOf: graphsFile, encoding: .utf8) {
            let pattern = #":graph-name\s+"([^"]+)"[\s\S]*?:updated-at\s+(\d+)"#
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let ns = text as NSString
                let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
                var best: (String, Int64)?
                for match in matches where match.numberOfRanges >= 3 {
                    let name = ns.substring(with: match.range(at: 1))
                    let updated = Int64(ns.substring(with: match.range(at: 2))) ?? 0
                    if let current = best, updated <= current.1 { continue }
                    best = (name, updated)
                }
                if let best { return best.0 }
            }
        }

        let client = LogseqClient(graph: "", cliPath: cliPath, logger: logger)
        if let graphs = try? client.listGraphs(), let first = graphs.first {
            return first
        }
        return "kbase"
    }

    func listGraphs() throws -> [String] {
        let data = try run(["graph", "list", "-o", "json"])
        let obj = try jsonObject(data)
        guard let dataObj = obj["data"] as? [String: Any],
              let graphs = dataObj["graphs"] as? [String] else {
            throw LogseqError(message: "Unexpected graph list response")
        }
        return graphs
    }

    func fetchCandidates(allDayHour: Int, allDayMinute: Int) throws -> [ReminderCandidate] {
        let scheduled = try fetchDateRows(property: "scheduled")
        let deadlines = try fetchDateRows(property: "deadline")
        let statuses = try fetchStatusMap()

        struct Merged {
            var title: String
            var page: String
            var scheduled: Int64?
            var deadline: Int64?
        }

        var merged: [String: Merged] = [:]
        for row in scheduled {
            var entry = merged[row.uuid] ?? Merged(title: row.title, page: row.page, scheduled: nil, deadline: nil)
            entry.title = row.title
            entry.page = row.page
            entry.scheduled = row.timestamp
            merged[row.uuid] = entry
        }
        for row in deadlines {
            var entry = merged[row.uuid] ?? Merged(title: row.title, page: row.page, scheduled: nil, deadline: nil)
            entry.title = row.title
            entry.page = row.page
            entry.deadline = row.timestamp
            merged[row.uuid] = entry
        }

        let calendar = Calendar.current
        var results: [ReminderCandidate] = []

        for (uuid, entry) in merged {
            let status = statuses[uuid]?.lowercased()
            if status == "done" || status == "canceled" || status == "cancelled" {
                continue
            }

            var dates: [(ReminderType, Int64)] = []
            if let scheduled = entry.scheduled, let deadline = entry.deadline, scheduled == deadline {
                dates = [(.deadline, deadline)]
            } else {
                if let scheduled = entry.scheduled { dates.append((.scheduled, scheduled)) }
                if let deadline = entry.deadline { dates.append((.deadline, deadline)) }
            }

            for (type, ms) in dates {
                let date = Date(timeIntervalSince1970: Double(ms) / 1000.0)
                let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let isMidnight = (comps.hour ?? 0) == 0 && (comps.minute ?? 0) == 0
                // Logseq stores milliseconds, but notifications fire on the
                // minute. Normalize so stored and fetched due dates match.
                var due = calendar.date(from: comps) ?? date
                if isMidnight, let adjusted = calendar.date(bySettingHour: allDayHour, minute: allDayMinute, second: 0, of: due) {
                    due = adjusted
                }
                results.append(ReminderCandidate(
                    uuid: uuid,
                    title: entry.title.isEmpty ? "Untitled block" : entry.title,
                    page: entry.page,
                    type: type,
                    due: due,
                    isAllDay: isMidnight
                ))
            }
        }

        return results.sorted { $0.due < $1.due }
    }

    func markDone(uuid: String) throws {
        let data = try run(["upsert", "task", "-g", graph, "--uuid", uuid, "--status", "done", "-o", "json"])
        let obj = try jsonObject(data)
        if let status = obj["status"] as? String, status != "ok" {
            let message = (obj["error"] as? [String: Any])?["message"] as? String ?? "Unknown Logseq error"
            throw LogseqError(message: message)
        }
        logger.log("Marked task \(uuid) done")
    }

    private func fetchDateRows(property: String) throws -> [RawBlockDate] {
        let edn = """
        [:find ?uuid ?title ?ts ?page
         :where
         [?b :logseq.property/\(property) ?ts]
         [?b :block/uuid ?uuid]
         [?b :block/title ?title]
         [?b :block/page ?p]
         [?p :block/name ?page]
         (not [?b :logseq.property/deleted-at _])
         (not [?p :logseq.property/deleted-at _])]
        """
        let rows = try query(edn)
        var out: [RawBlockDate] = []
        for row in rows {
            guard row.count >= 4,
                  let uuid = row[0] as? String,
                  let title = row[1] as? String,
                  let page = row[3] as? String,
                  let number = row[2] as? NSNumber else { continue }
            out.append(RawBlockDate(uuid: uuid, title: title, page: page, timestamp: number.int64Value))
        }
        return out
    }

    private func fetchStatusMap() throws -> [String: String] {
        let edn = """
        [:find ?uuid ?status
         :where
         [?b :block/uuid ?uuid]
         [?b :logseq.property/status ?s]
         [?s :block/title ?status]]
        """
        let rows = try query(edn)
        var out: [String: String] = [:]
        for row in rows {
            guard row.count >= 2, let uuid = row[0] as? String, let status = row[1] as? String else { continue }
            out[uuid] = status
        }
        return out
    }

    private func query(_ edn: String) throws -> [[Any]] {
        let data = try run(["query", "-g", graph, "--query", edn, "-o", "json"])
        let obj = try jsonObject(data)
        guard let status = obj["status"] as? String, status == "ok",
              let dataObj = obj["data"] as? [String: Any],
              let result = dataObj["result"] as? [[Any]] else {
            let message = (obj["error"] as? [String: Any])?["message"] as? String ?? "Unexpected Logseq query response"
            throw LogseqError(message: message)
        }
        return result
    }

    private func run(_ args: [String]) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: cliPath)
        process.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            throw LogseqError(message: "Could not start logseq CLI: \(error.localizedDescription)")
        }

        let watchdog = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 25, execute: watchdog)

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()

        if process.terminationStatus != 0 {
            let stderr = String(decoding: errData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let stdout = String(decoding: outData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw LogseqError(message: "logseq CLI failed (\(process.terminationStatus)): \(stderr.isEmpty ? stdout : stderr)")
        }
        return outData
    }

    private func jsonObject(_ data: Data) throws -> [String: Any] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LogseqError(message: "Invalid JSON from logseq CLI")
        }
        return obj
    }
}
