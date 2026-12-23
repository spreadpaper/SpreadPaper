import Testing
@testable import SpreadPaper

struct StarBannerTests {
    @Test func staysAwayUntilEnoughWallpapersWentUp() {
        #expect(!StarBanner.isDue(applies: 0, isAnswered: false))
        #expect(!StarBanner.isDue(applies: StarBanner.appliesBeforeAsking - 1, isAnswered: false))
    }

    @Test func asksFromTheThresholdOn() {
        #expect(StarBanner.isDue(applies: StarBanner.appliesBeforeAsking, isAnswered: false))
        #expect(StarBanner.isDue(applies: StarBanner.appliesBeforeAsking + 10, isAnswered: false))
    }

    @Test func neverAsksAgainOnceAnswered() {
        #expect(!StarBanner.isDue(applies: StarBanner.appliesBeforeAsking + 10, isAnswered: true))
    }
}
