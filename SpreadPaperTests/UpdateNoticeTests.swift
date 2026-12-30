import Foundation
import Testing
@testable import SpreadPaper

/// Which update message the gallery shows, and for how long "Later" lasts.
@MainActor
struct UpdateNoticeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func notice(
        waiting: String? = nil, isBlocked: Bool = false, completed: String? = nil,
        available: String? = nil, snoozed: (version: String, date: Date)? = nil
    ) -> UpdateNotice? {
        UpdateNotice.current(
            waiting: waiting, isBlocked: isBlocked, completed: completed,
            available: available, snoozed: snoozed, now: now
        )
    }

    @Test func aWaitingRestartComesFirst() {
        #expect(notice(waiting: "1.16.0", completed: "1.15.0", available: "1.16.0") == .restart(version: "1.16.0"))
        #expect(notice(waiting: "1.16.0", isBlocked: true) == .blocked(version: "1.16.0"))
        #expect(notice(completed: "1.15.0", available: "1.16.0") == .completed(version: "1.15.0"))
        #expect(notice(available: "1.16.0") == .available(version: "1.16.0"))
        #expect(notice() == nil)
    }

    @Test func laterHidesOneVersionForAFewDays() {
        let recent = now.addingTimeInterval(-UpdateNotice.snooze + 60)
        let old = now.addingTimeInterval(-UpdateNotice.snooze - 60)
        #expect(notice(available: "1.16.0", snoozed: ("1.16.0", recent)) == nil)
        #expect(notice(available: "1.16.0", snoozed: ("1.16.0", old)) == .available(version: "1.16.0"))
        #expect(notice(available: "1.17.0", snoozed: ("1.16.0", recent)) == .available(version: "1.17.0"))
    }

    @Test func checksDailyAndRetriesAFailureSooner() {
        let hour: TimeInterval = 60 * 60
        #expect(UpdateChecker.isCheckDue(last: nil, failed: false, now: now))
        #expect(!UpdateChecker.isCheckDue(last: now.addingTimeInterval(-23 * hour), failed: false, now: now))
        #expect(UpdateChecker.isCheckDue(last: now.addingTimeInterval(-24 * hour), failed: false, now: now))
        #expect(UpdateChecker.isCheckDue(last: now.addingTimeInterval(-hour), failed: true, now: now))
        #expect(!UpdateChecker.isCheckDue(last: now.addingTimeInterval(-hour / 2), failed: true, now: now))
    }
}
