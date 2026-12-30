import Foundation
import Testing
@testable import SpreadPaper

/// Requests to Wikimedia Commons and what the app makes of the replies.
struct WikimediaCommonsTests {
    /// One search hit as the API returns it.
    private func hit(
        id: Int = 1, index: Int = 1, title: String = "File:Mount Fuji.jpg", width: Int = 6000, height: Int = 4000,
        mime: String = "image/jpeg", artist: String = "Ana", license: String = "CC BY 4.0"
    ) -> [String: Any] {
        [
            "pageid": id, "title": title, "index": index,
            "imageinfo": [[
                "url": "https://upload.wikimedia.org/\(id).jpg",
                "descriptionurl": "https://commons.wikimedia.org/wiki/\(id)",
                "thumburl": "https://upload.wikimedia.org/thumb/\(id).jpg",
                "width": width, "height": height, "mime": mime, "user": "Uploader",
                "extmetadata": ["Artist": ["value": artist], "LicenseShortName": ["value": license]],
            ] as [String: Any]],
        ]
    }

    private func reply(_ hits: [[String: Any]], next: Int? = nil) throws -> Data {
        var body: [String: Any] = ["query": ["pages": hits]]
        if let next { body["continue"] = ["gsroffset": next, "continue": "gsroffset||"] }
        return try JSONSerialization.data(withJSONObject: body)
    }

    private func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    @Test func aSearchAsksForLargeAssessedPhotos() {
        let parameters = query(WikimediaCommons.searchURL("night sky", minimumWidth: 5120, cursor: "40"))
        #expect(parameters["gsrsearch"]?.hasPrefix("night sky haswbstatement:P6731=") == true)
        #expect(parameters["gsrsearch"]?.contains("filew:>5119") == true)
        #expect(parameters["gsroffset"] == "40")
    }

    @Test func anEmptySearchStaysOffline() async throws {
        let commons = WikimediaCommons(fetch: { _ in throw URLError(.notConnectedToInternet) })
        #expect(try await commons.search("  ", minimumWidth: 1920, cursor: nil).next == nil)
    }

    @Test func aPreviewIsTheLargerThumbnail() throws {
        let url = try #require(URL(string: "https://thumb.wikimedia.org/d/d2/A.jpg/500px-A.jpg?utm_source=x"))
        #expect(WikimediaCommons.previewURL(from: url).absoluteString
            == "https://thumb.wikimedia.org/d/d2/A.jpg/1280px-A.jpg?utm_source=x")
    }

    @Test func aPlusSignReachesTheServer() {
        let url = WikimediaCommons.searchURL("a+b", minimumWidth: 1920, cursor: nil)
        #expect(url.absoluteString.contains("a%2Bb"))
    }

    @Test func resultsKeepTheOrderOfRelevanceAndTheNextPage() throws {
        let data = try reply([hit(id: 7, index: 2), hit(id: 9, index: 1)], next: 40)
        let page = try WikimediaCommons.page(from: data, minimumWidth: 5000)
        #expect(page.images.map(\.id) == ["wikimedia-commons:9", "wikimedia-commons:7"])
        #expect(page.next == "40")
    }

    @Test func uprightSmallUnlicensedAndUnreadableFilesAreLeftOut() throws {
        let data = try reply([
            hit(id: 1, width: 4000, height: 6000), hit(id: 2, width: 3000, height: 2000),
            hit(id: 3, license: ""), hit(id: 4, mime: "image/tiff"), hit(id: 5),
        ])
        #expect(try WikimediaCommons.page(from: data, minimumWidth: 4000).images.map(\.id) == ["wikimedia-commons:5"])
    }

    @Test func aSearchWithoutHitsIsAnEmptyLastPage() throws {
        let page = try WikimediaCommons.page(from: Data(#"{"batchcomplete":true}"#.utf8), minimumWidth: 1920)
        #expect(page.images.isEmpty)
        #expect(page.next == nil)
    }

    @Test func anOverloadedSearchReadsAsBusy() {
        let data = Data(#"{"error":{"code":"cirrussearch-too-busy-error","info":"Search is currently too busy."}}"#.utf8)
        #expect(throws: ImageProviderError.busy) { try WikimediaCommons.page(from: data, minimumWidth: 1920) }
    }

    @Test(arguments: [(429, ImageProviderError.busy), (503, .busy), (403, .unexpectedReply)])
    func aRefusalIsToldApart(status: Int, expected: ImageProviderError) async {
        let commons = WikimediaCommons(fetch: { url in
            (Data(), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
        await #expect(throws: expected) { try await commons.search("sea", minimumWidth: 1920, cursor: nil) }
    }

    @Test func theAuthorLosesItsMarkup() {
        let html = #"<bdi><a href="//x" title="User:A">Tom &amp; Ana</a></bdi>"# + "\n"
        #expect(WikimediaCommons.plainText(html) == "Tom & Ana")
    }

    @Test(arguments: [
        ("Alchemist-hp (<a>talk</a>) (<a>www.pse-mendelejew.de</a>)", "Alchemist-hp"),
        ("Julian Herzog (<a>Website</a>)", "Julian Herzog"),
        ("Ximonic (Simo Räsänen)", "Ximonic (Simo Räsänen)"),
    ])
    func theAuthorLosesWikiLinks(html: String, name: String) {
        #expect(WikimediaCommons.author(from: html) == name)
    }

    @Test func anOverlongAuthorFieldFallsBackToTheUploader() throws {
        let data = try reply([hit(artist: String(repeating: "camera ", count: 20))])
        #expect(try WikimediaCommons.page(from: data, minimumWidth: 1920).images.first?.author == "Uploader")
    }

    @Test func theTitleLosesItsPrefixAndExtension() {
        #expect(WikimediaCommons.title(from: "File:St. Moritz.2020.jpg") == "St. Moritz.2020")
    }

    @MainActor @Test func theDownloadIsNamedAfterThePhotoAndItsMaker() throws {
        let data = try reply([hit(title: "File:Day/Night: \(String(repeating: "long ", count: 20)).jpg", artist: "Ana")])
        let image = try #require(try WikimediaCommons.page(from: data, minimumWidth: 1920).images.first)
        #expect(image.filename.hasSuffix("… (Ana, CC BY 4.0).jpg"))
        #expect(!image.filename.contains("/"))
        // The library keeps 80 characters of a name, and the credit is at the end.
        #expect(FilenameUtils.displayName(for: FilenameUtils.storedName(uuid: UUID(), originalFilename: image.filename))
            .hasSuffix("(Ana, CC BY 4.0)"))
    }
}
