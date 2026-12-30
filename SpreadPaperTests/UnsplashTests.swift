import Foundation
import Testing
@testable import SpreadPaper

/// Requests to the photo service and what the app makes of the replies.
struct UnsplashTests {
    private func photo(id: String = "a", title: String = "a lake", width: Int = 6000, height: Int = 4000) -> [String: Any] {
        [
            "id": id, "title": title, "author": "Ana",
            "authorURL": "https://unsplash.com/@ana", "pageURL": "https://unsplash.com/photos/\(id)",
            "imageURL": "https://images.unsplash.com/photo-1?ixid=x",
            "downloadLocation": "https://api.unsplash.com/photos/\(id)/download?ixid=x",
            "width": width, "height": height,
        ]
    }

    private func page(_ photos: [[String: Any]], next: Int? = nil, minimumWidth: Int = 1920) throws -> ImagePage {
        var body: [String: Any] = ["photos": photos]
        if let next { body["next"] = next }
        return try Unsplash.page(from: JSONSerialization.data(withJSONObject: body), minimumWidth: minimumWidth)
    }

    @Test func aSearchCarriesTheWordsAndThePage() {
        #expect(Unsplash.searchURL("a+b sea", cursor: "3").absoluteString
            == "https://spreadpaper.app/api/photos/search?q=a%2Bb%20sea&page=3")
        #expect(Unsplash.searchURL("", cursor: nil).absoluteString.hasSuffix("?q=&page=1"))
    }

    @Test func smallAndUprightPhotosAreLeftOut() throws {
        let page = try page(
            [photo(id: "small", width: 3000, height: 2000), photo(id: "tall", width: 4000, height: 6000), photo(id: "fits")],
            next: 2, minimumWidth: 4000
        )
        #expect(page.images.map(\.id) == ["unsplash:fits"])
        #expect(page.next == "2")
    }

    @Test func pictureAddressesKeepWhatUnsplashPutInThem() throws {
        let image = try #require(try page([photo()]).images.first)
        #expect(image.thumbnailURL.absoluteString == "https://images.unsplash.com/photo-1?ixid=x&fm=jpg&q=75&w=640")
        #expect(image.fullSizeURL.absoluteString == "https://images.unsplash.com/photo-1?ixid=x&fm=jpg&q=90")
        #expect(image.authorURL?.absoluteString == "https://unsplash.com/@ana?utm_source=spreadpaper&utm_medium=referral")
        #expect(image.title == "A lake")
    }

    @Test(arguments: [(429, ImageProviderError.busy), (503, .busy), (400, .unexpectedReply)])
    func aRefusalIsToldApart(status: Int, expected: ImageProviderError) async {
        let unsplash = Unsplash(fetch: { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
        await #expect(throws: expected) { try await unsplash.search("sea", minimumWidth: 1920, cursor: nil) }
    }

    @Test func aReplyThatIsNoListOfPhotosIsAnError() {
        #expect(throws: ImageProviderError.unexpectedReply) { try Unsplash.page(from: Data("<html>".utf8), minimumWidth: 1920) }
    }

    @Test func aPhotoThatWasUsedIsReported() async throws {
        let sent = Sent()
        let unsplash = Unsplash(fetch: { request in
            await sent.keep(request)
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 204, httpVersion: nil, headerFields: nil)!)
        })
        await unsplash.reportUse(of: try #require(try page([photo()]).images.first))
        let request = try #require(await sent.request)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString.contains("/used?location=https://api.unsplash.com/photos/a/download") == true)
    }

    private actor Sent {
        private(set) var request: URLRequest?
        func keep(_ request: URLRequest) { self.request = request }
    }

    @MainActor @Test func theDownloadIsNamedAfterThePhotoAndItsMaker() throws {
        let image = try #require(try page([photo(title: "Day/Night: \(String(repeating: "long ", count: 20))")]).images.first)
        #expect(image.filename.hasSuffix("… (Ana, Unsplash).jpg"))
        #expect(!image.filename.contains("/"))
        // The library keeps 80 characters of a name, and the credit is at the end.
        #expect(FilenameUtils.displayName(for: FilenameUtils.storedName(uuid: UUID(), originalFilename: image.filename))
            .hasSuffix("(Ana, Unsplash)"))
    }
}
