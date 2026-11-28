import AppKit
import Foundation
import UserNotifications

final class NotificationController: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private let logger: AgentLogger
    private let graphProvider: () -> String

    var onDone: ((String) -> Void)?
    var onOpen: ((String?) -> Void)?

    private let reminderCategory = "lrn.reminder"
    private let summaryCategory = "lrn.summary"
    private let doneAction = "lrn.done"
    private let openAction = "lrn.open"

    init(logger: AgentLogger, graphProvider: @escaping () -> String) {
        self.logger = logger
        self.graphProvider = graphProvider
        super.init()
    }

    func setup() {
        center.delegate = self
        registerCategories()
        center.getNotificationSettings { [weak self] settings in
            self?.logger.log("Notification authorization: \(self?.statusString(settings.authorizationStatus) ?? "unknown")")
        }
    }

    func requestAuthorization(completion: ((Bool) -> Void)? = nil) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
            if let error {
                self?.logger.log("Notification authorization error: \(error.localizedDescription)")
            } else {
                self?.logger.log("Notification authorization granted: \(granted)")
            }
            DispatchQueue.main.async { completion?(granted) }
        }
    }

    func authorizationStatus(completion: @escaping (UNAuthorizationStatus, String) -> Void) {
        center.getNotificationSettings { settings in
            completion(settings.authorizationStatus, self.statusString(settings.authorizationStatus))
        }
    }

    func schedule(
        candidates: [ReminderCandidate],
        completion: (([ReminderCandidate], [ReminderCandidate]) -> Void)? = nil
    ) {
        let desiredIDs = Set(candidates.map(\.notificationID))

        center.getPendingNotificationRequests { [weak self] pending in
            guard let self else { return }
            let stale = pending
                .map(\.identifier)
                .filter { $0.hasPrefix("lrn.") && !desiredIDs.contains($0) }
            if !stale.isEmpty {
                self.center.removePendingNotificationRequests(withIdentifiers: stale)
            }
        }

        guard !candidates.isEmpty else {
            completion?([], [])
            return
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var scheduled: [ReminderCandidate] = []
        var failed: [ReminderCandidate] = []

        for candidate in candidates {
            let content = UNMutableNotificationContent()
            content.title = candidate.title
            content.subtitle = "\(candidate.type.label) • \(candidate.page)"
            content.body = bodyText(for: candidate)
            content.sound = .default
            content.categoryIdentifier = reminderCategory
            content.threadIdentifier = "logseq-reminders"
            content.userInfo = [
                "kind": "reminder",
                "key": candidate.key,
                "uuid": candidate.uuid,
                "type": candidate.type.rawValue,
                "due": candidate.dueISO8601
            ]

            var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: candidate.due)
            components.calendar = Calendar.current
            components.timeZone = TimeZone.current
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(
                identifier: candidate.notificationID,
                content: content,
                trigger: trigger
            )

            group.enter()
            center.add(request) { [weak self] error in
                lock.lock()
                if let error {
                    failed.append(candidate)
                    lock.unlock()
                    self?.logger.log("Failed to schedule \(candidate.key): \(error.localizedDescription)")
                } else {
                    scheduled.append(candidate)
                    lock.unlock()
                }
                group.leave()
            }
        }

        group.notify(queue: .global()) { [weak self] in
            self?.logger.log("Scheduled \(scheduled.count) notification(s)")
            completion?(scheduled, failed)
        }
    }

    func sendTest() {
        let content = UNMutableNotificationContent()
        content.title = "Logseq Reminders test"
        content.body = "If you can see this, native notifications are working."
        content.sound = .default
        content.categoryIdentifier = summaryCategory
        content.userInfo = ["kind": "test"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        center.add(UNNotificationRequest(identifier: "lrn.test.\(UUID().uuidString)", content: content, trigger: trigger)) { [weak self] error in
            if let error {
                self?.logger.log("Test notification failed: \(error.localizedDescription)")
            } else {
                self?.logger.log("Test notification queued")
            }
        }
    }

    func sendCatchUp(_ missed: [MissedReminder], completion: @escaping () -> Void) {
        let unique = Dictionary(grouping: missed, by: \.key).compactMap { $0.value.first }
        guard !unique.isEmpty else {
            completion()
            return
        }

        let sorted = unique.sorted { $0.due > $1.due }
        let latest = Array(sorted.prefix(3))
        let group = DispatchGroup()

        if sorted.count > 3 {
            group.enter()
            sendSummary(count: sorted.count, items: sorted) {
                group.leave()
            }
        }

        for item in latest {
            group.enter()
            sendCatchUpItem(item) {
                group.leave()
            }
        }

        group.notify(queue: .global()) {
            self.logger.log("Catch-up notifications sent for \(sorted.count) reminder(s)")
            completion()
        }
    }

    func removeNotifications(uuid: String) {
        let ids = ReminderType.allCases.map { "lrn.reminder.\(uuid).\($0.rawValue)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func removeAllPending() {
        center.getPendingNotificationRequests { [weak self] pending in
            guard let self else { return }
            let ids = pending.map(\.identifier).filter { $0.hasPrefix("lrn.") }
            self.center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    func deliveredIdentifiers(completion: @escaping ([String: String]) -> Void) {
        center.getDeliveredNotifications { notifications in
            var out: [String: String] = [:]
            for notification in notifications {
                let due = notification.request.content.userInfo["due"] as? String ?? ""
                out[notification.request.identifier] = due
            }
            completion(out)
        }
    }

    func pendingScheduledRecords(completion: @escaping ([String: ScheduledRecord]) -> Void) {
        center.getPendingNotificationRequests { requests in
            let formatter = ISO8601DateFormatter()
            var out: [String: ScheduledRecord] = [:]
            for request in requests where request.identifier.hasPrefix("lrn.reminder.") {
                let info = request.content.userInfo
                guard let key = info["key"] as? String,
                      let dueValue = info["due"] as? String,
                      let due = formatter.date(from: dueValue) else { continue }
                out[key] = ScheduledRecord(due: due, scheduledAt: Date())
            }
            completion(out)
        }
    }

    func openBlock(uuid: String?) {
        let graph = graphProvider()
        var components = URLComponents()
        components.scheme = "logseq"
        components.host = "graph"
        components.path = "/" + graph
        if let uuid, !uuid.isEmpty {
            components.queryItems = [URLQueryItem(name: "block-id", value: uuid)]
        }
        guard let url = components.url else { return }
        DispatchQueue.main.async {
            NSWorkspace.shared.open(url)
        }
    }

    func openNotificationSettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!
        DispatchQueue.main.async {
            NSWorkspace.shared.open(url)
        }
    }

    func activateAppForPermissionPrompt() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let uuid = info["uuid"] as? String
        let action = response.actionIdentifier

        if action == doneAction, let uuid {
            logger.log("Notification action: Done for \(uuid)")
            onDone?(uuid)
        } else if action == openAction || action == UNNotificationDefaultActionIdentifier {
            logger.log("Notification action: Open for \(uuid ?? "graph")")
            onOpen?(uuid)
        }
        completionHandler()
    }

    // MARK: - Private

    private func registerCategories() {
        let done = UNNotificationAction(identifier: doneAction, title: "Mark Done", options: [])
        let open = UNNotificationAction(identifier: openAction, title: "Open in Logseq", options: [.foreground])
        let reminder = UNNotificationCategory(
            identifier: reminderCategory,
            actions: [done, open],
            intentIdentifiers: [],
            options: []
        )
        let summaryOpen = UNNotificationAction(identifier: openAction, title: "Open Logseq", options: [.foreground])
        let summary = UNNotificationCategory(
            identifier: summaryCategory,
            actions: [summaryOpen],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([reminder, summary])
    }

    private func sendCatchUpItem(_ item: MissedReminder, completion: @escaping () -> Void) {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.subtitle = "Missed \(item.type) • \(item.page)"
        content.body = "Was due \(formatted(item.due, isAllDay: false)). Open Logseq to mark it done."
        content.sound = .default
        content.categoryIdentifier = reminderCategory
        content.threadIdentifier = "logseq-reminders"
        content.userInfo = [
            "kind": "catchup",
            "key": item.key,
            "uuid": item.uuid,
            "type": item.type,
            "due": ISO8601DateFormatter().string(from: item.due)
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        center.add(UNNotificationRequest(
            identifier: "lrn.catchup.\(item.key)",
            content: content,
            trigger: trigger
        )) { [weak self] error in
            if let error {
                self?.logger.log("Catch-up notification failed for \(item.key): \(error.localizedDescription)")
            }
            completion()
        }
    }

    private func sendSummary(count: Int, items: [MissedReminder], completion: @escaping () -> Void) {
        let content = UNMutableNotificationContent()
        content.title = "\(count) reminders missed"
        let lines = items.prefix(5).map { "\($0.title) — \(formatted($0.due, isAllDay: false))" }
        content.body = lines.joined(separator: "\n") + (count > 5 ? "\n…and \(count - 5) more" : "")
        content.sound = .default
        content.categoryIdentifier = summaryCategory
        content.threadIdentifier = "logseq-reminders"
        content.userInfo = ["kind": "summary"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        center.add(UNNotificationRequest(
            identifier: "lrn.catchup.summary",
            content: content,
            trigger: trigger
        )) { [weak self] error in
            if let error {
                self?.logger.log("Summary notification failed: \(error.localizedDescription)")
            }
            completion()
        }
    }

    private func bodyText(for candidate: ReminderCandidate) -> String {
        let time = formatted(candidate.due, isAllDay: candidate.isAllDay)
        if candidate.isAllDay {
            return "All-day reminder for \(time)."
        }
        return "\(candidate.type.label) for \(time)."
    }

    private func formatted(_ date: Date, isAllDay: Bool) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = isAllDay ? .none : .short
        return formatter.string(from: date)
    }

    private func statusString(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "not-determined"
        case .denied: return "denied"
        case .authorized: return "authorized"
        case .provisional: return "provisional"
        case .ephemeral: return "ephemeral"
        @unknown default: return "unknown"
        }
    }
}
