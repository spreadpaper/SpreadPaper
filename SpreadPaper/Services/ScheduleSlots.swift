import Foundation

/// Default start times for images added to a Dynamic schedule. Pure, so the
/// editor's choice of a time can be tested without a view.
nonisolated enum ScheduleSlots {
    /// Times the first images of a new schedule take, in the order they are added.
    static let dayPhases: [(hour: Int, minute: Int)] = [
        (7, 0), (9, 0), (12, 0), (15, 0), (17, 0), (19, 0), (21, 0), (23, 0),
        (1, 0), (3, 0), (5, 0), (6, 0), (8, 0), (10, 0), (14, 0), (16, 0)
    ]

    /// The time the next image of a schedule starts at, given the times it already holds.
    /// The first images take `dayPhases` in order. Past those, the new image goes in the
    /// middle of the longest stretch of the day no image covers, on the minute menu's step,
    /// so a long schedule never piles its later images on one time.
    static func nextTime(after existing: [(hour: Int, minute: Int)]) -> (hour: Int, minute: Int) {
        if existing.count < dayPhases.count {
            let phase = dayPhases[existing.count]
            let taken = Set(existing.map { TimeFieldMath.wrapped($0.hour * 60 + $0.minute) })
            if !taken.contains(phase.hour * 60 + phase.minute) { return phase }
        }
        guard !existing.isEmpty else { return dayPhases[0] }

        let day = TimeFieldMath.minutesPerDay
        let starts = Set(existing.map { TimeFieldMath.wrapped($0.hour * 60 + $0.minute) }).sorted()
        var gapStart = starts[starts.count - 1]
        var gapLength = starts[0] + day - gapStart
        for (earlier, later) in zip(starts, starts.dropFirst()) where later - earlier > gapLength {
            gapStart = earlier
            gapLength = later - earlier
        }

        let step = TimeFieldMath.minuteStep
        let middle = (gapLength / 2) / step * step
        let time = TimeFieldMath.wrapped(gapStart + (middle > 0 ? middle : gapLength / 2))
        return (time / 60, time % 60)
    }
}
