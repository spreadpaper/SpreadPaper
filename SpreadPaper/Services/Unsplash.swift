// SpreadPaper/Services/Unsplash.swift

import Foundation

/// Searches Unsplash through the website, which holds the key and shares results
/// between everyone who looks for the same thing. Its side is `worker/photos.ts`
/// in the website repository. The pictures come from Unsplash directly.
nonisolated struct Unsplash: ImageProvider {
    let id = "unsplash"
    let name = "Unsplash"

    private static let service = URL(string: "https://spreadpaper.app/api/photos/")!

    /// Performs one request. Replaced in tests.
    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = {
        // A search gives up where a thumbnail would wait, because someone is looking at a spinner.
        try await OnlineImageLoader.fetch($0, waitingAtMost: 5)
    }

    func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage {
        let (data, response) = try await fetch(URLRequest(url: Self.searchURL(query, cursor: cursor)))
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 429 || status >= 500 ? ImageProviderError.busy : .unexpectedReply
        }
        return try Self.page(from: data, minimumWidth: minimumWidth)
    }

    /// Unsplash counts this as a download for the photographer, and requires it.
    func reportUse(of image: OnlineImage) async {
        guard let location = image.useReportURL else { return }
        var request = URLRequest(url: Self.address("used", [URLQueryItem(name: "location", value: location.absoluteString)]))
        request.httpMethod = "POST"
        _ = try? await fetch(request)
    }

    static func searchURL(_ query: String, cursor: String?) -> URL {
        address("search", [URLQueryItem(name: "q", value: query), URLQueryItem(name: "page", value: cursor ?? "1")])
    }

    /// Reads one reply. Photos too small for the displays are left out.
    static func page(from data: Data, minimumWidth: Int) throws -> ImagePage {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw ImageProviderError.unexpectedReply
        }
        let images = reply.photos
            .filter { $0.width >= minimumWidth && $0.width > $0.height }
            .map { photo in
                OnlineImage(
                    id: "unsplash:\(photo.id)",
                    title: photo.title.prefix(1).uppercased() + photo.title.dropFirst(),
                    author: photo.author,
                    source: "Unsplash",
                    authorURL: credited(photo.authorURL),
                    pageURL: credited(photo.pageURL),
                    // Twice the height of a row, and enough for a panorama to stay sharp.
                    thumbnailURL: sized(photo.imageURL, width: photo.width > photo.height * 5 / 2 ? 1280 : 640),
                    previewURL: sized(photo.imageURL, width: 1600),
                    fullSizeURL: sized(photo.imageURL, width: nil),
                    useReportURL: photo.downloadLocation,
                    width: photo.width,
                    height: photo.height
                )
            }
        return ImagePage(images: images, next: reply.next.map(String.init))
    }

    /// A JPEG of the photo, `width` pixels wide or at its own size. The address keeps
    /// what it already carries, because Unsplash counts views by it.
    private static func sized(_ url: URL, width: Int?) -> URL {
        var items = [URLQueryItem(name: "fm", value: "jpg"), URLQueryItem(name: "q", value: width == nil ? "90" : "75")]
        if let width { items.append(URLQueryItem(name: "w", value: "\(width)")) }
        return url.appending(queryItems: items)
    }

    /// Unsplash asks links to its site to say where a visitor came from.
    private static func credited(_ url: URL) -> URL {
        url.appending(queryItems: [
            URLQueryItem(name: "utm_source", value: "spreadpaper"),
            URLQueryItem(name: "utm_medium", value: "referral"),
        ])
    }

    private static func address(_ path: String, _ items: [URLQueryItem]) -> URL {
        var components = URLComponents(url: service.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = items
        // A plus sign is legal in a query, but the server reads it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }

    private struct Reply: Decodable {
        struct Photo: Decodable {
            let id: String
            let title: String
            let author: String
            let authorURL: URL
            let pageURL: URL
            let imageURL: URL
            let downloadLocation: URL
            let width: Int
            let height: Int
        }

        let photos: [Photo]
        let next: Int?
    }
}
