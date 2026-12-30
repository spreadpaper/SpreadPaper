// SpreadPaper/Services/WikimediaCommons.swift

import Foundation

/// Searches Wikimedia Commons, which needs no key and has only freely licensed files.
/// Results are limited to photos its community marked as featured or quality images,
/// because a plain search also returns maps, scans and diagrams.
nonisolated struct WikimediaCommons: ImageProvider {
    let id = "wikimedia-commons"
    let name = "Wikimedia Commons"

    /// Fetches one URL. Replaced in tests.
    var fetch: @Sendable (URL) async throws -> (Data, URLResponse) = {
        // A search gives up where a thumbnail would wait, because someone is looking at a spinner.
        try await OnlineImageLoader.fetch($0, waitingAtMost: 5)
    }

    /// What an empty search field shows: featured pictures picked by hand, all at least
    /// `ImageSearch.widthRange.upperBound` wide. The list ships with the app, so opening
    /// the picker searches nothing.
    static let startingPhotos: [OnlineImage] = {
        guard let file = Bundle.main.url(forResource: "StartingPhotos", withExtension: "json"),
              let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([OnlineImage].self, from: data)) ?? []
    }()

    private static let pageSize = 40

    /// One of the widths Wikimedia keeps ready. Others are slower or refused.
    private static let thumbnailWidth = 500

    /// Width of a preview, and of a panorama's thumbnail, which would be too low otherwise.
    private static let previewWidth = 1280

    /// Largest original to offer, in the kilobytes the search filter counts in.
    private static let maximumKilobytes = 40_000

    func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return ImagePage(images: Self.startingPhotos, next: nil) }

        let (data, response) = try await fetch(Self.searchURL(words, minimumWidth: minimumWidth, cursor: cursor))
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw status == 429 || status >= 500 ? ImageProviderError.busy : .unexpectedReply
        }
        return try Self.page(from: data, minimumWidth: minimumWidth)
    }

    static func searchURL(_ query: String, minimumWidth: Int, cursor: String?) -> URL {
        // P6731 is the "Commons quality assessment" property: featured picture or quality image.
        let search = [
            query,
            "haswbstatement:P6731=Q63348049|P6731=Q63348069",
            "filetype:bitmap",
            "filew:>\(minimumWidth - 1)",
            "filesize:<\(maximumKilobytes)",
        ].joined(separator: " ")

        var parameters = [
            "action": "query",
            "format": "json",
            "formatversion": "2",
            "generator": "search",
            "gsrsearch": search,
            "gsrnamespace": "6",
            "gsrlimit": "\(pageSize)",
            "prop": "imageinfo",
            "iiprop": "url|size|mime|user|extmetadata",
            "iiurlwidth": "\(thumbnailWidth)",
            "iiextmetadatafilter": "Artist|LicenseShortName",
        ]
        parameters["gsroffset"] = cursor

        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        components.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // A plus sign is legal in a query, but the server reads it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }

    /// Reads one reply. Files the app cannot use, or that lack a licence, are left out.
    static func page(from data: Data, minimumWidth: Int) throws -> ImagePage {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            throw ImageProviderError.unexpectedReply
        }
        if let error = reply.error {
            let isBusy = error.code.contains("too-busy") || error.code == "ratelimited" || error.code == "maxlag"
            throw isBusy ? ImageProviderError.busy : .unexpectedReply
        }
        let images = (reply.query?.pages ?? [])
            .sorted { ($0.index ?? .max) < ($1.index ?? .max) }
            .compactMap { image(from: $0, minimumWidth: minimumWidth) }
        return ImagePage(images: images, next: reply.continue?.gsroffset.map(String.init))
    }

    private static func image(from page: Reply.Page, minimumWidth: Int) -> OnlineImage? {
        guard let info = page.imageinfo?.first,
              ["image/jpeg", "image/png"].contains(info.mime),
              info.width >= minimumWidth, info.width > info.height,
              let thumbnail = info.thumburl,
              let license = info.extmetadata?["LicenseShortName"]?.value, !license.isEmpty
        else { return nil }

        let artist = author(from: info.extmetadata?["Artist"]?.value ?? "")
        let preview = previewURL(from: thumbnail)
        return OnlineImage(
            id: "wikimedia-commons:\(page.pageid)",
            title: title(from: page.title),
            // Some author fields hold a whole table of camera details.
            author: artist.isEmpty || artist.count > 60 ? info.user ?? "Unknown author" : artist,
            license: license,
            pageURL: info.descriptionurl,
            thumbnailURL: info.width > info.height * 5 / 2 ? preview : thumbnail,
            previewURL: preview,
            fullSizeURL: info.url,
            width: info.width,
            height: info.height
        )
    }

    /// The same thumbnail at the preview width, which is part of its address.
    static func previewURL(from url: URL) -> URL {
        let address = url.absoluteString
            .replacingOccurrences(of: "/\(thumbnailWidth)px-", with: "/\(previewWidth)px-")
        return URL(string: address) ?? url
    }

    /// "File:Mount Fuji.jpg" as "Mount Fuji".
    static func title(from pageTitle: String) -> String {
        let name = pageTitle.hasPrefix("File:") ? String(pageTitle.dropFirst(5)) : pageTitle
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }

    /// The name in an author field, without the "(talk)" and website links wiki users add to theirs.
    static func author(from html: String) -> String {
        plainText(html)
            .replacingOccurrences(
                of: #"\s*\([^)]*(talk|website|www\.|https?:)[^)]*\)"#, with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .trimmingCharacters(in: .whitespaces)
    }

    /// Text of a small HTML fragment, without its tags.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
        for (entity, character) in [
            ("&nbsp;", " "), ("&#160;", " "), ("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"),
            ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&"),
        ] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The parts of the reply the app reads.
    private struct Reply: Decodable {
        struct Continue: Decodable { let gsroffset: Int? }
        struct Failure: Decodable { let code: String }
        struct Query: Decodable { let pages: [Page]? }

        struct Page: Decodable {
            let pageid: Int
            let title: String
            let index: Int?
            let imageinfo: [Info]?
        }

        struct Info: Decodable {
            let url: URL
            let descriptionurl: URL
            let thumburl: URL?
            let width: Int
            let height: Int
            let mime: String
            let user: String?
            let extmetadata: [String: Metadata]?
        }

        /// A value is usually a string, but some fields hold a number.
        struct Metadata: Decodable {
            let value: String?

            enum CodingKeys: CodingKey { case value }

            init(from decoder: any Decoder) throws {
                value = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .value)
            }
        }

        let `continue`: Continue?
        let error: Failure?
        let query: Query?
    }
}
