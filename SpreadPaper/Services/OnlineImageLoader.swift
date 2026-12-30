// SpreadPaper/Services/OnlineImageLoader.swift

import CoreGraphics
import Foundation
import ImageIO

/// Holds requests to a server back after it asked for fewer, for as long as it said.
actor RequestPause {
    private var pauses: [String: ContinuousClock.Instant] = [:]

    /// Returns when `host` welcomes requests again. Throws at once when that takes
    /// longer than `limit` seconds.
    func wait(for host: String?, atMost limit: Double) async throws {
        while let until = pauses[host ?? ""], until > .now {
            guard until - .now <= .seconds(limit) else { throw ImageProviderError.busy }
            try await Task.sleep(until: until, clock: .continuous)
        }
    }

    /// Starts a pause of `seconds`, or five when the server named no time.
    func begin(for host: String?, seconds: Double?) {
        let end = ContinuousClock.now + .seconds(min(max(seconds ?? 5, 1), 3600))
        pauses[host ?? ""] = max(pauses[host ?? ""] ?? end, end)
    }
}

/// Fetches thumbnails and full-size photos for the online picker, from the cache when it can.
nonisolated enum OnlineImageLoader {
    /// Says which app is asking. `OnlineImageCache`
    /// does the caching, because thumbnails come without a lifetime of their own.
    private static let session: URLSession = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = [
            "User-Agent": "SpreadPaper/\(version) (https://github.com/spreadpaper/SpreadPaper)"
        ]
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    private static let pause = RequestPause()

    /// One request, held back while a server's pause lasts.
    static func fetch(_ request: URLRequest, waitingAtMost limit: Double) async throws -> (Data, URLResponse) {
        try await pause.wait(for: request.url?.host(), atMost: limit)
        let (data, response) = try await session.data(for: request)
        await respect(response)
        return (data, response)
    }

    /// Nil when the image cannot be loaded. Tries once more after a refusal.
    static func image(_ url: URL) async -> CGImage? {
        if let data = OnlineImageCache.thumbnails.data(for: url.absoluteString) { return decode(data) }

        // A tile that only flashes by while scrolling never reaches the network.
        try? await Task.sleep(for: .milliseconds(150))
        for _ in 0..<2 {
            guard !Task.isCancelled else { return nil }
            guard let (data, response) = try? await fetch(URLRequest(url: url), waitingAtMost: 120) else { return nil }
            guard isOK(response) else { continue }
            guard let image = decode(data) else { return nil }
            OnlineImageCache.thumbnails.store(data, for: url.absoluteString)
            return image
        }
        return nil
    }

    /// Returns the file of the full-size photo, downloading it the first time.
    static func download(_ image: OnlineImage) async throws -> URL {
        let destination = OnlineImageCache.photos.file(for: image.id, name: image.filename)
        if FileManager.default.fileExists(atPath: destination.path) {
            // Counts as used today, so it outlives photos nobody picked again.
            try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path)
            return destination
        }

        try await pause.wait(for: image.fullSizeURL.host(), atMost: 30)
        let (file, response) = try await session.download(from: image.fullSizeURL)
        defer { try? FileManager.default.removeItem(at: file) }
        await respect(response)
        guard isOK(response), ThumbnailRenderer.pixelSize(of: file) != nil else {
            throw ImageProviderError.unexpectedReply
        }
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(at: file, to: destination)
        return destination
    }

    private static func respect(_ response: URLResponse) async {
        guard let reply = response as? HTTPURLResponse, [429, 503].contains(reply.statusCode) else { return }
        await pause.begin(for: reply.url?.host(), seconds: reply.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
    }

    private static func isOK(_ response: URLResponse) -> Bool {
        (response as? HTTPURLResponse)?.statusCode == 200
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
