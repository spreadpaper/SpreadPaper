import CoreGraphics
import Foundation
import Testing
@testable import SpreadPaper

struct SpaceLayoutTests {
    private static func space(_ id: Int, type: Int = 0) -> [String: Any] {
        ["id64": id, "ManagedSpaceID": id, "type": type, "uuid": "uuid-\(id)"]
    }

    private static func entry(_ display: String, current: [String: Any], spaces: [[String: Any]]) -> [String: Any] {
        ["Display Identifier": display, "Current Space": current, "Spaces": spaces]
    }

    @Test func readsEachDisplaysDesktops() {
        let layout = SpaceLayout.parse([
            Self.entry("A", current: Self.space(1), spaces: [Self.space(1), Self.space(2)]),
            Self.entry("B", current: Self.space(4), spaces: [Self.space(3), Self.space(4)]),
        ], displays: ["A": 10, "B": 20])
        #expect(layout == SpaceLayout(desktops: [1, 2, 3, 4], current: [10: 1, 20: 4]))
    }

    @Test func oneSharedEntryCoversEveryDisplay() {
        let layout = SpaceLayout.parse([
            Self.entry("Main", current: Self.space(1), spaces: [Self.space(1), Self.space(2)]),
        ], displays: ["A": 10, "B": 20])
        #expect(layout == SpaceLayout(desktops: [1, 2], current: [10: 1, 20: 1]))
    }

    @Test func fullScreenAppsAreNotDesktops() {
        let layout = SpaceLayout.parse([
            Self.entry("A", current: Self.space(9, type: 4), spaces: [Self.space(1), Self.space(9, type: 4)]),
        ], displays: ["A": 10])
        #expect(layout == SpaceLayout(desktops: [1], current: [10: 9]))
    }

    @Test func desktopsOfADisconnectedDisplayAreLeftOut() {
        let layout = SpaceLayout.parse([
            Self.entry("A", current: Self.space(1), spaces: [Self.space(1)]),
            Self.entry("Gone", current: Self.space(5), spaces: [Self.space(5)]),
        ], displays: ["A": 10])
        #expect(layout == SpaceLayout(desktops: [1], current: [10: 1]))
    }

    @Test func anUnexpectedShapeReadsAsUnavailable() {
        #expect(SpaceLayout.parse([], displays: ["A": 10]) == nil)
        #expect(SpaceLayout.parse([["Display Identifier": "A"]], displays: ["A": 10]) == nil)
        #expect(SpaceLayout.parse([
            Self.entry("A", current: Self.space(1), spaces: [["id64": 1]]),
        ], displays: ["A": 10]) == nil)
        // One of the two displays is missing from the reply.
        #expect(SpaceLayout.parse([
            Self.entry("A", current: Self.space(1), spaces: [Self.space(1)]),
        ], displays: ["A": 10, "B": 20]) == nil)
    }
}

struct SpaceRunTests {
    private static func layout(_ desktops: Set<Int>, _ current: [CGDirectDisplayID: Int]) -> SpaceLayout {
        SpaceLayout(desktops: desktops, current: current)
    }

    @Test func theDesktopsOnScreenAtTheApplyAreDone() {
        let run = SpaceRun(appliedOn: Self.layout([1, 2, 3, 4], [10: 1, 20: 3]))
        #expect(run.done == [1, 3])
        #expect(run.pending == [2, 4])
        #expect(run.total == 4)
        #expect(!run.isFinished)
    }

    @Test func aSingleDesktopLeavesNothingToFollow() {
        #expect(SpaceRun(appliedOn: Self.layout([1], [10: 1])).isFinished)
    }

    @Test func applyingFromAFullScreenAppCountsNoDesktopAsDone() {
        let run = SpaceRun(appliedOn: Self.layout([1, 2], [10: 9]))
        #expect(run.pending == [1, 2])
    }

    @Test func eachDesktopIsSetOnce() {
        var run = SpaceRun(appliedOn: Self.layout([1, 2, 3], [10: 1]))
        let second = Self.layout([1, 2, 3], [10: 2])
        #expect(run.displaysToSet(in: second) == [10])
        run.markSet([10], before: second, after: second)
        #expect(run.displaysToSet(in: second).isEmpty)
        #expect(run.pending == [3])
    }

    @Test func onlyTheDisplayThatSwitchedIsSet() {
        let run = SpaceRun(appliedOn: Self.layout([1, 2, 3, 4], [10: 1, 20: 3]))
        #expect(run.displaysToSet(in: Self.layout([1, 2, 3, 4], [10: 2, 20: 3])) == [10])
    }

    @Test func aDesktopSharedByEveryDisplayNeedsThemAll() {
        var run = SpaceRun(appliedOn: Self.layout([1, 2], [10: 1, 20: 1]))
        let second = Self.layout([1, 2], [10: 2, 20: 2])
        #expect(run.displaysToSet(in: second) == [10, 20])
        run.markSet([10], before: second, after: second)
        #expect(run.pending == [2])
        run.markSet([10, 20], before: second, after: second)
        #expect(run.isFinished)
    }

    @Test func aDesktopSwitchedAwayFromMeanwhileStaysPending() {
        var run = SpaceRun(appliedOn: Self.layout([1, 2, 3], [10: 1]))
        run.markSet([10], before: Self.layout([1, 2, 3], [10: 2]), after: Self.layout([1, 2, 3], [10: 3]))
        #expect(run.pending == [2, 3])
    }

    @Test func aRemovedDesktopNoLongerHoldsTheRunOpen() {
        var run = SpaceRun(appliedOn: Self.layout([1, 2], [10: 1]))
        run.forgetRemoved(in: Self.layout([1], [10: 1]))
        #expect(run.isFinished)
    }

    @Test func aDesktopAddedLaterIsLeftAlone() {
        var run = SpaceRun(appliedOn: Self.layout([1, 2], [10: 1]))
        let grown = Self.layout([1, 2, 7], [10: 7])
        run.forgetRemoved(in: grown)
        #expect(run.pending == [2])
        #expect(run.displaysToSet(in: grown).isEmpty)
    }

    @Test @MainActor func theBannerCountsDesktops() {
        let run = SpaceRun(appliedOn: Self.layout([1, 2, 3], [10: 1]))
        #expect(SpaceRunBanner.title(for: run) == "Wallpaper set on 1 of 3 desktops")
    }

    /// The call behind the setting is private, so this says when a new macOS drops it.
    @Test @MainActor func thisMacOSSaysWhichDesktopsExist() {
        #expect(SpaceReader.read() != nil, "the setting is disabled on this version of macOS")
    }
}
