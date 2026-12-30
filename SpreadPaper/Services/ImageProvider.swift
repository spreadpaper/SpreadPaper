// SpreadPaper/Services/ImageProvider.swift

import Foundation

/// One photo a provider found, with what the app needs to show, credit and download it.
nonisolated struct OnlineImage: Identifiable, Hashable, Codable, Sendable {
    /// Unique across providers, so two sources can never clash in one list.
    let id: String
    let title: String
    let author: String
    let license: String

    /// Page on the provider's site that names the author and the licence.
    let pageURL: URL
    let thumbnailURL: URL

    /// Large enough to judge the photo by before the original is downloaded.
    let previewURL: URL
    let fullSizeURL: URL
    let width: Int
    let height: Int

    var credit: String { "\(author), \(license)" }

    /// Name the download is stored under. It carries the credit, so a saved
    /// wallpaper still says who made it.
    var filename: String {
        let ext = fullSizeURL.pathExtension.lowercased()
        let base = "\(Self.shortened(title, to: 40)) (\(Self.shortened(author, to: 22)), \(license))"
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        return "\(base).\(ext.isEmpty ? "jpg" : ext)"
    }

    private static func shortened(_ text: String, to limit: Int) -> String {
        text.count <= limit ? text : text.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// One batch of results. `next` is nil when there is nothing more to fetch.
nonisolated struct ImagePage: Codable, Sendable {
    var images: [OnlineImage]
    var next: String?
}

/// Why a search failed, as far as the user can do something about it.
nonisolated enum ImageProviderError: Error, Equatable {
    /// The provider asked for fewer requests or is overloaded.
    case busy
    case unexpectedReply
}

/// A source of photos the picker can search. To add one, write a type that
/// conforms and list it in `ImageProviders.all`; the picker does the rest.
///
/// The app is open source, so a key in it is public. A provider that needs a
/// secret key has to go through a server that holds it.
nonisolated protocol ImageProvider: Sendable {
    /// Stable name that is never shown.
    var id: String { get }
    var name: String { get }

    /// Photos for `query`, or a good first set when it is empty. Every result is
    /// at least `minimumWidth` pixels wide and wider than it is tall.
    /// `cursor` is the `next` of the page before, or nil for the first one.
    func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage
}

nonisolated enum ImageProviders {
    /// Whether the app offers the online search at all. Off, because Wikimedia Commons refuses
    /// most searches as too busy. Turn it on together with a source that answers reliably.
    static let areOffered = false

    /// Every source the picker offers, the default one first.
    static let all: [any ImageProvider] = [CachedImageProvider(source: WikimediaCommons())]
}

/// Remembers every page of results for a week, so a search that was done before
/// costs the provider nothing. Failures are not kept. While the provider is busy,
/// an older page stands in.
nonisolated struct CachedImageProvider: ImageProvider {
    let source: any ImageProvider
    var cache = OnlineImageCache.searches

    var id: String { source.id }
    var name: String { source.name }

    func search(_ query: String, minimumWidth: Int, cursor: String?) async throws -> ImagePage {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let key = [source.id, words, "\(minimumWidth)", cursor ?? ""].joined(separator: "|")
        if let page = page(for: key) { return page }
        do {
            let page = try await source.search(words, minimumWidth: minimumWidth, cursor: cursor)
            if !words.isEmpty, let data = try? JSONEncoder().encode(page) { cache.store(data, for: key) }
            return page
        } catch ImageProviderError.busy {
            // Last month's photos beat an apology.
            guard let old = page(for: key, ofAnyAge: true) else { throw ImageProviderError.busy }
            return old
        }
    }

    private func page(for key: String, ofAnyAge: Bool = false) -> ImagePage? {
        cache.data(for: key, ofAnyAge: ofAnyAge).flatMap { try? JSONDecoder().decode(ImagePage.self, from: $0) }
    }
}
