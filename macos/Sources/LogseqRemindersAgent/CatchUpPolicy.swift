import Foundation

struct CatchUpEvaluation {
    var recordedDeliveries: [String: NotifiedRecord] = [:]
    var newMissed: [MissedReminder] = []
}

enum CatchUpPolicy {
    /// Decides which past-due candidates were actually missed.
    ///
    /// A reminder counts as delivered once the agent has handed a notification
    /// for it to macOS. Dismissing, opening, or clearing that notification
    /// removes it from Notification Center, so the delivered list is only a
    /// fallback for requests the agent no longer has a scheduling record for.
    static func evaluate(
        past: [ReminderCandidate],
        notified: [String: NotifiedRecord],
        scheduled: [String: ScheduledRecord],
        existingMissedKeys: Set<String>,
        delivered: [String: String],
        now: Date
    ) -> CatchUpEvaluation {
        var evaluation = CatchUpEvaluation()

        for candidate in past {
            let key = candidate.key

            if let record = notified[key], record.due.map({ $0.isSameMinute(as: candidate.due) }) ?? true {
                continue
            }

            if let record = scheduled[key], record.due.isSameMinute(as: candidate.due) {
                continue
            }

            if delivered[candidate.notificationID] == candidate.dueISO8601 {
                evaluation.recordedDeliveries[key] = NotifiedRecord(
                    at: now,
                    reason: "system-delivered",
                    due: candidate.due
                )
                continue
            }

            guard !existingMissedKeys.contains(key) else { continue }
            evaluation.newMissed.append(MissedReminder(
                key: key,
                uuid: candidate.uuid,
                title: candidate.title,
                page: candidate.page,
                type: candidate.type.rawValue,
                due: candidate.due,
                notifiedAt: nil
            ))
        }

        return evaluation
    }
}
