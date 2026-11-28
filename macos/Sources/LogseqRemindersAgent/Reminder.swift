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
    var notificationID: String { "lrn.reminder.\(uuid).\(type.rawValue)" }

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

extension Date {
    func isSameMinute(as other: Date) -> Bool {
        Int(timeIntervalSince1970 / 60) == Int(other.timeIntervalSince1970 / 60)
    }
}

struct NotifiedRecord: Codable, Sendable {
    var at: Date
    var reason: String
    var due: Date?
}

struct ScheduledRecord: Codable, Sendable {
    var due: Date
    var scheduledAt: Date
}

struct AgentState: Codable, Sendable {
    var notified: [String: NotifiedRecord] = [:]
    var scheduled: [String: ScheduledRecord] = [:]
    var missed: [MissedReminder] = []
    var pendingActions: [PendingAction] = []
    var lastPoll: Date?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case notified
        case scheduled
        case missed
        case pendingActions
        case lastPoll
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        notified = try container.decodeIfPresent([String: NotifiedRecord].self, forKey: .notified) ?? [:]
        scheduled = try container.decodeIfPresent([String: ScheduledRecord].self, forKey: .scheduled) ?? [:]
        missed = try container.decodeIfPresent([MissedReminder].self, forKey: .missed) ?? []
        pendingActions = try container.decodeIfPresent([PendingAction].self, forKey: .pendingActions) ?? []
        lastPoll = try container.decodeIfPresent(Date.self, forKey: .lastPoll)
    }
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
