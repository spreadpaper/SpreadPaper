import Testing
@testable import SpreadPaper

/// Issue #158: a Dynamic schedule takes any number of images, and each one
/// added past the preset phases starts at a time of its own.
struct ScheduleSlotsTests {
    /// Adds `count` images one after another, the way the editor does.
    private static func fill(_ count: Int) -> [(hour: Int, minute: Int)] {
        var times: [(hour: Int, minute: Int)] = []
        for _ in 0..<count { times.append(ScheduleSlots.nextTime(after: times)) }
        return times
    }

    private static func minutes(_ times: [(hour: Int, minute: Int)]) -> [Int] {
        times.map { $0.hour * 60 + $0.minute }
    }

    @Test func anEmptyScheduleStartsAtTheFirstPhase() {
        let time = ScheduleSlots.nextTime(after: [])
        #expect(time.hour == 7 && time.minute == 0)
    }

    @Test func theFirstImagesTakeTheDayPhasesInOrder() {
        let times = Self.fill(ScheduleSlots.dayPhases.count)
        #expect(Self.minutes(times) == Self.minutes(ScheduleSlots.dayPhases))
    }

    @Test func theSeventeenthImageSplitsTheGapAcrossMidnight() {
        // The phases leave two-hour gaps; the first found runs from 23:00 to 01:00.
        let time = ScheduleSlots.nextTime(after: ScheduleSlots.dayPhases)
        #expect(time.hour == 0 && time.minute == 0)
    }

    @Test func everyImageOfALongScheduleGetsItsOwnTime() {
        let times = Self.minutes(Self.fill(96))
        #expect(Set(times).count == 96)
    }

    @Test func aLongScheduleStaysOnTheMinuteMenusStep() {
        for time in Self.minutes(Self.fill(96)) {
            #expect(time % TimeFieldMath.minuteStep == 0)
        }
    }

    @Test func aPhaseAlreadyTakenGivesWayToTheLongestGap() {
        // The first image was moved to 09:00, the second phase's time,
        // so the second image goes opposite it on the clock.
        let time = ScheduleSlots.nextTime(after: [(9, 0)])
        #expect(time.hour == 21 && time.minute == 0)
    }

    @Test func theLongestGapIsSplitInTheMiddle() {
        // Hourly from 02:00 to 16:00, plus 22:00: the longest gap is 16:00 to 22:00.
        let existing = (2...16).map { (hour: $0, minute: 0) } + [(hour: 22, minute: 0)]
        let time = ScheduleSlots.nextTime(after: existing)
        #expect(time.hour == 19 && time.minute == 0)
    }
}
