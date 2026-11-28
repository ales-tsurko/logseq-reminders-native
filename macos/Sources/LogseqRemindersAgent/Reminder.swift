import Foundation

enum ReminderType: String, Codable, Sendable, CaseIterable {
    case scheduled
    case deadline

    var label: String {
        switch self {
        case .scheduled: return "Scheduled"
        case .deadline: return "Deadline"
        }
    }
}

struct ReminderCandidate: Sendable, Identifiable, Equatable {
    let uuid: String
    let title: String
    let page: String
    let type: ReminderType
    let due: Date
    let isAllDay: Bool

    var key: String { "\(uuid):\(type.rawValue)" }
    var id: String { key }

    var dueISO8601: String {
        ISO8601DateFormatter().string(from: due)
    }

    var dueLocal: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = isAllDay ? .none : .short
        return formatter.string(from: due)
    }
}

struct RawBlockDate: Sendable {
    var uuid: String
    var title: String
    var page: String
    var timestamp: Int64
}

struct MissedReminder: Codable, Sendable, Identifiable, Equatable {
    var key: String
    var uuid: String
    var title: String
    var page: String
    var type: String
    var due: Date
    var notifiedAt: Date?

    var id: String { key }
}

struct PendingAction: Codable, Sendable, Identifiable, Equatable {
    var uuid: String
    var action: String
    var createdAt: Date
    var attempts: Int

    var id: String { "\(uuid)-\(action)" }
}

struct NotifiedRecord: Codable, Sendable {
    var at: Date
    var reason: String
    var due: Date?
}

struct AgentState: Codable, Sendable {
    var notified: [String: NotifiedRecord] = [:]
    var missed: [MissedReminder] = []
    var pendingActions: [PendingAction] = []
    var lastPoll: Date?
}

struct AgentStatusPayload: Codable, Sendable {
    struct ConfigView: Codable, Sendable {
        let graph: String
        let allDayTime: String
        let pollIntervalSeconds: Int
        let catchUpHours: Int
        let scheduleHorizonDays: Int
        let paused: Bool
        let apiPort: Int
        let logseqCliPath: String
    }

    struct ReminderView: Codable, Sendable {
        let key: String
        let uuid: String
        let title: String
        let page: String
        let type: String
        let due: String
        let dueLocal: String
        let isAllDay: Bool
        let missed: Bool
    }

    let ok: Bool
    let version: String
    let graph: String
    let paused: Bool
    let notificationPermission: String
    let notificationPermissionDetail: String
    let lastPoll: String?
    let lastError: String?
    let config: ConfigView
    let upcoming: [ReminderView]
    let missed: [ReminderView]
    let pendingActions: [PendingAction]
    let logPath: String
}

struct HTTPResponse {
    var status: Int = 200
    var headers: [String: String] = [:]
    var body: Data = Data()

    static func json(_ object: Any, status: Int = 200) -> HTTPResponse {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8)
        return HTTPResponse(status: status, headers: ["Content-Type": "application/json; charset=utf-8"], body: data)
    }

    static func text(_ text: String, status: Int = 200, contentType: String = "text/plain; charset=utf-8") -> HTTPResponse {
        HTTPResponse(status: status, headers: ["Content-Type": contentType], body: Data(text.utf8))
    }

    static func error(_ message: String, status: Int = 400) -> HTTPResponse {
        json(["ok": false, "error": message], status: status)
    }
}
