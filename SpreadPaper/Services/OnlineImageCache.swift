// SpreadPaper/Services/OnlineImageCache.swift

import CryptoKit
import Foundation

/// Files from online photo sources kept on this Mac, so nothing is fetched twice.
/// They live in the caches folder, which macOS may empty when the disk fills up.
nonisolated struct OnlineImageCache: Sendable {
    let folder: URL

    /// Seconds an entry stays usable.
    let lifetime: TimeInterval

    private static let day: TimeInterval = 86_400

    static let root = URL.cachesDirectory.appending(path: "OnlineImages", directoryHint: .isDirectory)

    /// Result pages. New photos do appear, so these expire first.
    static let searches = OnlineImageCache(folder: root.appending(path: "searches"), lifetime: 7 * day)
    static let thumbnails = OnlineImageCache(folder: root.appending(path: "thumbnails"), lifetime: 30 * day)
    static let photos = OnlineImageCache(folder: root.appending(path: "photos"), lifetime: 30 * day)

    /// Where the entry for `key` lives. A `name` gives it a readable filename in a folder of its own.
    func file(for key: String, name: String? = nil) -> URL {
        let hash = SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        let entry = folder.appending(path: hash)
        return name.map { entry.appending(path: $0) } ?? entry
    }

    func data(for key: String, ofAnyAge: Bool = false, now: Date = Date()) -> Data? {
        let file = file(for: key)
        guard let written = Self.modified(file), ofAnyAge || now.timeIntervalSince(written) < lifetime else { return nil }
        return try? Data(contentsOf: file)
    }

    /// A failed write only means the next request goes online again.
    func store(_ data: Data, for key: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(for: key), options: .atomic)
    }

    /// Deletes files older than 30 days, then the oldest ones until `limit` bytes remain.
    static func prune(_ root: URL = root, limit: Int = 500_000_000, now: Date = Date()) {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey]
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys))?
            .compactMap { $0 as? URL } ?? []
        var total = 0
        let newestFirst = files
            .compactMap { file -> (file: URL, date: Date, size: Int)? in
                guard let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true,
                      let date = values.contentModificationDate else { return nil }
                return (file, date, values.fileSize ?? 0)
            }
            .sorted { $0.date > $1.date }
        for entry in newestFirst {
            total += entry.size
            if total > limit || now.timeIntervalSince(entry.date) > 30 * day {
                try? FileManager.default.removeItem(at: entry.file)
            }
        }
    }

    private static func modified(_ file: URL) -> Date? {
        try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    }
}
