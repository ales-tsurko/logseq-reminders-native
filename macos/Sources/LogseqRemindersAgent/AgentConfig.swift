import Foundation

struct AgentConfig: Codable, Sendable {
    var graph: String = ""
    var logseqCliPath: String = ""
    var allDayTime: String = "09:00"
    var pollIntervalSeconds: Int = 60
    var catchUpHours: Int = 24
    var scheduleHorizonDays: Int = 7
    var paused: Bool = false
    var apiPort: Int = 47823

    static func load() -> AgentConfig {
        AgentPaths.ensure()
        guard let data = try? Data(contentsOf: AgentPaths.config),
              let cfg = try? JSONDecoder.iso.decode(AgentConfig.self, from: data) else {
            return AgentConfig()
        }
        return cfg
    }

    func save() throws {
        AgentPaths.ensure()
        let data = try JSONEncoder.pretty.encode(self)
        try data.write(to: AgentPaths.config, options: .atomic)
    }

    var allDayComponents: (hour: Int, minute: Int) {
        let parts = allDayTime.split(separator: ":").compactMap { Int($0) }
        let hour = parts.count > 0 ? min(max(parts[0], 0), 23) : 9
        let minute = parts.count > 1 ? min(max(parts[1], 0), 59) : 0
        return (hour, minute)
    }

    var clampedPollInterval: Int {
        min(max(pollIntervalSeconds, 15), 600)
    }

    var clampedCatchUpHours: Int {
        min(max(catchUpHours, 1), 72)
    }

    var clampedHorizonDays: Int {
        min(max(scheduleHorizonDays, 1), 30)
    }
}

extension JSONEncoder {
    static var pretty: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
