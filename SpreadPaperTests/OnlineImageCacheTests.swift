import Foundation
import Testing
@testable import SpreadPaper

/// What the online photo search keeps, and how long.
struct OnlineImageCacheTests {
    private actor Counter {
        private(set) var searches: [String] = []
        func add(_ query: String) { searches.append(query) }
    }

    private nonisolated struct CountingProvider: ImageProvider {
        let id = "counting"
        let name = "Counting"
        let counter: Counter
        var failure: ImageProviderError?

        func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage {
            await counter.add(query)
            if let failure { throw failure }
            return ImagePage(images: [], next: "40")
        }
    }

    private func cache() -> OnlineImageCache {
        OnlineImageCache(
            folder: FileManager.default.temporaryDirectory.appending(path: "OnlineImageCacheTests-\(UUID().uuidString)"),
            lifetime: 60
        )
    }

    @Test func theSameSearchGoesOnlineOnce() async throws {
        let counter = Counter()
        let provider = CachedImageProvider(source: CountingProvider(counter: counter), cache: cache())
        for query in ["Night sky", " night  SKY "] {
            #expect(try await provider.search(query, minimumWidth: 1920, cursor: nil).next == "40")
        }
        #expect(await counter.searches == ["night sky"])
        _ = try await provider.search("night sky", minimumWidth: 1920, cursor: "40")
        _ = try await provider.search("night sky", minimumWidth: 5120, cursor: nil)
        #expect(await counter.searches.count == 3)
    }

    @Test func aFailedSearchIsNotRemembered() async {
        let counter = Counter()
        let provider = CachedImageProvider(source: CountingProvider(counter: counter, failure: .busy), cache: cache())
        for _ in 0..<2 {
            await #expect(throws: ImageProviderError.busy) {
                try await provider.search("sea", minimumWidth: 1920, cursor: nil)
            }
        }
        #expect(await counter.searches.count == 2)
    }

    @Test func anExpiredSearchStandsInWhileTheSourceIsBusy() async throws {
        let folder = cache().folder
        let expired = OnlineImageCache(folder: folder, lifetime: 0)
        let counter = Counter()
        let working = CachedImageProvider(source: CountingProvider(counter: counter), cache: expired)
        let busy = CachedImageProvider(source: CountingProvider(counter: counter, failure: .busy), cache: expired)
        _ = try await working.search("sea", minimumWidth: 1920, cursor: nil)
        #expect(try await busy.search("sea", minimumWidth: 1920, cursor: nil).next == "40")
        #expect(await counter.searches.count == 2)
    }

    @Test func anEntryExpires() {
        let cache = cache()
        cache.store(Data("a".utf8), for: "key")
        #expect(cache.data(for: "key") == Data("a".utf8))
        #expect(cache.data(for: "key", now: Date(timeIntervalSinceNow: 61)) == nil)
    }

    @Test func pruningDropsOldFilesAndThenTheOldestOverTheLimit() throws {
        let cache = cache()
        for (key, age) in [("new", 0.0), ("older", 100), ("oldest", 200), ("expired", 31 * 86_400)] {
            cache.store(Data(count: 10), for: key)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: cache.file(for: key).path
            )
        }
        OnlineImageCache.prune(cache.folder, limit: 20)
        let left = ["new", "older", "oldest", "expired"].filter {
            FileManager.default.fileExists(atPath: cache.file(for: $0).path)
        }
        #expect(left == ["new", "older"])
    }

    @Test func aPauseHoldsRequestsBackUnlessItTakesTooLong() async throws {
        let pause = RequestPause()
        try await pause.wait(for: "a", atMost: 0)
        await pause.begin(for: "a", seconds: 60)
        await #expect(throws: ImageProviderError.busy) { try await pause.wait(for: "a", atMost: 5) }
        // Another server has nothing to do with it.
        try await pause.wait(for: "b", atMost: 0)
    }
}
