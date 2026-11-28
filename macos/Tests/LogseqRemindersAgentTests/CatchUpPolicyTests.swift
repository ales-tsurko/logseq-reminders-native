import XCTest
@testable import LogseqRemindersAgent

final class CatchUpPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testScheduledReminderIsNotMissedAfterDismissal() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [:],
            scheduled: [
                candidate.key: ScheduledRecord(
                    due: candidate.due,
                    scheduledAt: now.addingTimeInterval(-120)
                )
            ],
            existingMissedKeys: [],
            delivered: [:],
            now: now
        )

        XCTAssertTrue(evaluation.newMissed.isEmpty)
        XCTAssertTrue(evaluation.recordedDeliveries.isEmpty)
    }

    func testDeliveredReminderIsRecordedWithoutSchedulingHistory() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [:],
            scheduled: [:],
            existingMissedKeys: [],
            delivered: [candidate.notificationID: candidate.dueISO8601],
            now: now
        )

        XCTAssertTrue(evaluation.newMissed.isEmpty)
        XCTAssertEqual(evaluation.recordedDeliveries[candidate.key]?.reason, "system-delivered")
        XCTAssertEqual(evaluation.recordedDeliveries[candidate.key]?.due, candidate.due)
    }

    func testUnscheduledPastReminderIsMissed() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [:],
            scheduled: [:],
            existingMissedKeys: [],
            delivered: [:],
            now: now
        )

        XCTAssertEqual(evaluation.newMissed.count, 1)
        XCTAssertEqual(evaluation.newMissed.first?.key, candidate.key)
        XCTAssertEqual(evaluation.newMissed.first?.uuid, candidate.uuid)
        XCTAssertEqual(evaluation.newMissed.first?.title, candidate.title)
        XCTAssertNil(evaluation.newMissed.first?.notifiedAt)
    }

    func testAlreadyNotifiedReminderIsSkipped() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))

        for due in [candidate.due, nil] as [Date?] {
            let evaluation = CatchUpPolicy.evaluate(
                past: [candidate],
                notified: [
                    candidate.key: NotifiedRecord(at: now, reason: "catch-up", due: due)
                ],
                scheduled: [:],
                existingMissedKeys: [],
                delivered: [:],
                now: now
            )

            XCTAssertTrue(evaluation.newMissed.isEmpty)
        }
    }

    func testSubMinuteTimestampNoiseStillMatchesStoredRecord() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60 + 0.866))
        let storedDue = now.addingTimeInterval(-60)

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [:],
            scheduled: [
                candidate.key: ScheduledRecord(
                    due: storedDue,
                    scheduledAt: now.addingTimeInterval(-120)
                )
            ],
            existingMissedKeys: [],
            delivered: [:],
            now: now
        )

        XCTAssertTrue(evaluation.newMissed.isEmpty)
    }

    func testChangedDueDateIsMissed() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))
        let previousDue = candidate.due.addingTimeInterval(-3_600)

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [
                candidate.key: NotifiedRecord(at: now, reason: "catch-up", due: previousDue)
            ],
            scheduled: [
                candidate.key: ScheduledRecord(
                    due: previousDue,
                    scheduledAt: now.addingTimeInterval(-7_200)
                )
            ],
            existingMissedKeys: [],
            delivered: [:],
            now: now
        )

        XCTAssertEqual(evaluation.newMissed.count, 1)
    }

    func testExistingMissedItemIsNotDuplicated() {
        let candidate = makeCandidate(due: now.addingTimeInterval(-60))

        let evaluation = CatchUpPolicy.evaluate(
            past: [candidate],
            notified: [:],
            scheduled: [:],
            existingMissedKeys: [candidate.key],
            delivered: [:],
            now: now
        )

        XCTAssertTrue(evaluation.newMissed.isEmpty)
    }

    func testStateDecodesWithoutScheduledMap() throws {
        let data = Data(#"{"notified":{},"missed":[],"pendingActions":[]}"#.utf8)
        let state = try JSONDecoder.iso.decode(AgentState.self, from: data)

        XCTAssertTrue(state.scheduled.isEmpty)
        XCTAssertTrue(state.notified.isEmpty)
        XCTAssertTrue(state.missed.isEmpty)
    }

    func testStateRoundTripsScheduledRecords() throws {
        let due = now.addingTimeInterval(600)
        var state = AgentState()
        state.scheduled["reminder:scheduled"] = ScheduledRecord(due: due, scheduledAt: now)

        let data = try JSONEncoder.pretty.encode(state)
        let decoded = try JSONDecoder.iso.decode(AgentState.self, from: data)

        XCTAssertEqual(decoded.scheduled["reminder:scheduled"]?.due, due)
        XCTAssertEqual(decoded.scheduled["reminder:scheduled"]?.scheduledAt, now)
    }

    private func makeCandidate(due: Date) -> ReminderCandidate {
        ReminderCandidate(
            uuid: "6AE37749-0D0F-4209-AC0C-F2C6DDD54130",
            title: "Feed Nicey",
            page: "reminders",
            type: .scheduled,
            due: due,
            isAllDay: false
        )
    }
}
