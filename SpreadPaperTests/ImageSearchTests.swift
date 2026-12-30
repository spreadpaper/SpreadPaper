import Foundation
import Testing
@testable import SpreadPaper

/// Hands out prepared replies in order and remembers which cursors it was asked for.
private actor FakeReplies {
    private var replies: [Result<ImagePage, any Error>]
    private(set) var cursors: [String?] = []

    init(_ replies: [Result<ImagePage, any Error>]) { self.replies = replies }

    func next(_ cursor: String?) throws -> ImagePage {
        cursors.append(cursor)
        return replies.isEmpty ? ImagePage(images: [], next: nil) : try replies.removeFirst().get()
    }
}

private nonisolated struct FakeProvider: ImageProvider {
    let id = "fake"
    let name = "Fake"
    let replies: FakeReplies

    func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage {
        try await replies.next(cursor)
    }
}

/// Paging, retries and messages of the online photo search.
@MainActor
struct ImageSearchTests {
    private func image(_ id: Int) -> OnlineImage {
        let url = URL(string: "https://example.org/\(id).jpg")!
        return OnlineImage(
            id: "\(id)", title: "\(id)", author: "Ana", source: "Fake", authorURL: nil,
            pageURL: url, thumbnailURL: url, previewURL: url, fullSizeURL: url, useReportURL: nil, width: 6000, height: 3000
        )
    }

    private func page(_ ids: Range<Int>, next: String? = nil) -> Result<ImagePage, any Error> {
        .success(ImagePage(images: ids.map(image), next: next))
    }

    private func search(_ replies: [Result<ImagePage, any Error>]) async -> (ImageSearch, FakeReplies) {
        let fake = FakeReplies(replies)
        let search = ImageSearch(provider: FakeProvider(replies: fake), retryDelays: [.zero, .zero])
        search.start("sea", minimumWidth: 1920)
        await search.settled()
        return (search, fake)
    }

    @Test func reachingTheEndOfTheListFetchesTheNextPage() async {
        let (search, fake) = await search([page(0..<40, next: "40"), page(40..<50)])
        search.loadMore(after: image(3))
        #expect(search.phase == .idle)

        search.loadMore(after: image(39))
        await search.settled()
        #expect(search.images.count == 50)
        #expect(search.phase == .finished)
        #expect(await fake.cursors == [nil, "40"])
    }

    @Test func aPhotoOnTwoPagesIsListedOnce() async {
        let (search, _) = await search([page(0..<10, next: "10"), page(8..<12)])
        search.loadMore(after: image(9))
        await search.settled()
        #expect(search.images.map(\.id) == (0..<12).map(String.init))
    }

    @Test func pagesWithNothingUsableAreSkippedUpToALimit() async {
        let (found, _) = await search([page(0..<0, next: "40"), page(0..<3, next: "80")])
        #expect(found.images.count == 3)
        #expect(found.phase == .idle)

        let (none, fake) = await search(Array(repeating: page(0..<0, next: "40"), count: 20))
        #expect(none.phase == .finished)
        #expect(await fake.cursors.count == 5)
    }

    @Test func aBusySourceIsAskedAgain() async {
        let (search, _) = await search([.failure(ImageProviderError.busy), page(0..<2)])
        #expect(search.images.count == 2)
    }

    @Test func aFailedPageKeepsThePhotosAndCanBeRetried() async {
        let (search, fake) = await search([page(0..<5, next: "5"), .failure(URLError(.notConnectedToInternet)), page(5..<6)])
        search.loadMore(after: image(4))
        await search.settled()
        #expect(search.images.count == 5)
        #expect(search.phase == .failed("You're offline. Connect to the internet, then try again."))

        search.retry()
        await search.settled()
        #expect(search.images.count == 6)
        #expect(await fake.cursors == [nil, "5", "5"])
    }

    @Test func aNewSearchReplacesTheOldResults() async {
        let (search, _) = await search([page(0..<5, next: "5"), page(20..<22)])
        search.start("forest", minimumWidth: 1920)
        #expect(search.images.isEmpty)
        await search.settled()
        #expect(search.images.map(\.id) == ["20", "21"])
    }

    @Test func thePhotoWidthFollowsTheDisplaysWithinReason() {
        #expect(ImageSearch.minimumWidth(forCanvas: CGSize(width: 1440, height: 900)) == 1920)
        #expect(ImageSearch.minimumWidth(forCanvas: CGSize(width: 5120, height: 1440)) == 4000)
        #expect(ImageSearch.minimumWidth(forCanvas: CGSize(width: 1692, height: 3008)) == 4000)
        #expect(ImageSearch.minimumWidth(forCanvas: CGSize(width: 11520, height: 2160)) == 4000)
        #expect(ImageSearch.minimumWidth(forCanvas: CGSize(width: 3456, height: 1117)) == 3456)
    }
}
