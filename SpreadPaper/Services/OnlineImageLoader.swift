// SpreadPaper/Services/OnlineImageLoader.swift

import CoreGraphics
import Foundation
import ImageIO

/// Fetches thumbnails and full-size photos for the online picker.
nonisolated enum OnlineImageLoader {
    /// Says which app is asking, which Wikimedia requires, and opens few
    /// connections at once. Thumbnails stay in the cache while scrolling back.
    static let session: URLSession = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let configuration = URLSessionConfiguration.default
        configuration.httpAdditionalHeaders = [
            "User-Agent": "SpreadPaper/\(version) (https://github.com/spreadpaper/SpreadPaper)"
        ]
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    /// Where downloads wait until the wallpaper is saved, which copies them.
    static let folder = FileManager.default.temporaryDirectory
        .appending(path: "OnlineImages", directoryHint: .isDirectory)

    /// Drops downloads from earlier launches.
    static func removeDownloads() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Nil when the thumbnail cannot be loaded. Tries again after a refusal.
    static func thumbnail(_ url: URL) async -> CGImage? {
        for wait in [0, 1, 3] {
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return nil }
            guard let (data, response) = try? await session.data(from: url), isOK(response) else { continue }
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }
        return nil
    }

    /// Downloads the full-size photo and returns the file. A photo that was
    /// fetched before in this session is not fetched again.
    static func download(_ image: OnlineImage) async throws -> URL {
        let destination = destination(for: image)
        if FileManager.default.fileExists(atPath: destination.path) { return destination }

        let (file, response) = try await session.download(from: image.fullSizeURL)
        defer { try? FileManager.default.removeItem(at: file) }
        guard isOK(response), ThumbnailRenderer.pixelSize(of: file) != nil else {
            throw ImageProviderError.unexpectedReply
        }
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.moveItem(at: file, to: destination)
        return destination
    }

    /// Each photo has a folder of its own, so equal titles do not collide.
    static func destination(for image: OnlineImage) -> URL {
        folder
            .appending(path: image.id.replacingOccurrences(of: "/", with: "-"), directoryHint: .isDirectory)
            .appending(path: image.filename)
    }

    private static func isOK(_ response: URLResponse) -> Bool {
        (response as? HTTPURLResponse)?.statusCode == 200
    }
}
