import AppKit
import Foundation
import os

/// Counts only; file names appear at `.public`, full paths never do.
private nonisolated let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SpreadPaper", category: "migration")

/// Copies a library written by an earlier version into the app's own folder.
/// Works on a folder the user picked, and records only what really arrived.
/// Never removes anything from the source.
enum LegacyDataMigration {
    /// UserDefaults key recording that an import happened, which retires the banner.
    /// It can be set while the earlier library was never copied, so it says nothing about removal.
    nonisolated static let completedKey = "legacyDataMigrationCompleted"

    /// UserDefaults key recording that every wallpaper in the earlier library was seen to arrive.
    nonisolated static let verifiedKey = "legacyLibraryVerified"

    /// UserDefaults key listing the ids of the wallpapers that arrived.
    /// One deleted here afterwards still counts, so its source can go too.
    nonisolated static let arrivedIDsKey = "legacyImportedPresetIDs"

    /// UserDefaults key recording that the banner was waved away for good.
    nonisolated static let bannerSuppressedKey = "legacyImportBannerSuppressed"

    /// What a single copy attempt did.
    enum Outcome: Equatable {
        case destinationAlreadyPopulated
        case legacyMissing
        case legacyUnreadable
        case migrated(copied: Int, failed: Int)
    }

    /// What an import from a folder the user picked did.
    enum ImportOutcome: Equatable {
        case noWallpapersFound
        case unreadable
        case imported(count: Int)
    }

    /// Data root of an earlier version, under the real home folder.
    /// `NSHomeDirectory()` would answer with the app's own folder.
    nonisolated static func defaultLegacyRoot() -> URL {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home, isDirectory: true)
            .appending(path: "Library/Application Support/SpreadPaper", directoryHint: .isDirectory)
    }

    /// Whether the gallery should raise the offer on its own.
    /// Pure over the four facts a launch can observe.
    nonisolated static func needsImport(
        completed: Bool, suppressed: Bool, legacyExists: Bool, destinationHasPresets: Bool
    ) -> Bool {
        !completed && !suppressed && legacyExists && !destinationHasPresets
    }

    /// Whether the import is still worth offering somewhere findable.
    /// True until every wallpaper in the earlier library was seen to arrive.
    nonisolated static func canOffer(verified: Bool, legacyExists: Bool) -> Bool {
        !verified && legacyExists
    }

    /// Whether the earlier library can be cleared away now.
    /// Only once its wallpapers are safely here.
    nonisolated static func canRemove(verified: Bool, legacyExists: Bool) -> Bool {
        verified && legacyExists
    }

    /// Whether every wallpaper in `url` has been brought in at some point.
    /// A record that cannot be read counts as no.
    nonisolated static func hasArrived(libraryAt url: URL, defaults: UserDefaults) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let presets = decodedPresets(in: url) else { return false }
        let arrived = Set(defaults.stringArray(forKey: arrivedIDsKey) ?? [])
        return presets.allSatisfy { arrived.contains($0.id.uuidString) }
    }

    /// Whether these two names point at the same folder on disk.
    /// Symlinks resolve first, so an alias cannot slip past.
    nonisolated static func isSameFolder(_ one: URL, _ other: URL) -> Bool {
        one.resolvingSymlinksInPath().standardizedFileURL
            == other.resolvingSymlinksInPath().standardizedFileURL
    }

    /// Whether `url` holds a library an earlier version wrote.
    /// Reads through the access a chosen folder grants.
    nonisolated static func holdsLibrary(at url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return FileManager.default.fileExists(atPath: url.appending(path: PresetStore.filename).path)
    }

    /// Moves a library the user picked to the Trash, where it can be fetched back.
    /// The folder named by `inUse` is refused, whatever the user picked,
    /// and so is one holding a wallpaper that never arrived here.
    static func removeLibrary(at url: URL, inUse: URL, defaults: UserDefaults) async -> Bool {
        guard !isSameFolder(url, inUse) else {
            logger.error("Refused to move the folder in use to the Trash")
            return false
        }
        guard hasArrived(libraryAt: url, defaults: defaults) else {
            logger.error("Refused to move wallpapers that were never imported to the Trash")
            return false
        }

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let recycled: Bool = await withCheckedContinuation { continuation in
            NSWorkspace.shared.recycle([url]) { @Sendable _, error in
                continuation.resume(returning: error == nil)
            }
        }
        guard recycled else {
            logger.error("Moving the legacy library to the Trash failed")
            return false
        }
        return true
    }

    /// Brings the library in `source` into `destination` and records what arrived.
    /// Wallpapers already in `destination` are kept; only unseen ones are added.
    /// A folder holding no library changes nothing. Importing again fills in what is missing.
    /// Only `legacyRoot`, the library the app offers by itself, can be recorded as fully here.
    nonisolated static func importLibrary(
        from source: URL, destination: URL, defaults: UserDefaults, legacyRoot: URL = defaultLegacyRoot()
    ) -> ImportOutcome {
        // A folder picked in the open panel is readable without this call, which then answers false.
        // Starting the scope anyway covers the folders that do hand one out, for the whole copy.
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        guard fm.fileExists(atPath: source.appending(path: PresetStore.filename).path) else {
            return .noWallpapersFound
        }
        // Without a readable record there is no telling what should arrive.
        guard let incoming = decodedPresets(in: source) else { return .unreadable }

        guard fm.fileExists(atPath: destination.appending(path: PresetStore.filename).path) else {
            switch run(legacyRoot: source, destination: destination) {
            case .migrated:
                // Counted from what is now on disk, not from what the source claimed.
                guard let landed = decodedPresets(in: destination) else { return .unreadable }
                record(incoming, from: source, in: destination, defaults: defaults, legacyRoot: legacyRoot)
                return .imported(count: landed.count)
            case .legacyUnreadable:
                return .unreadable
            case .destinationAlreadyPopulated, .legacyMissing:
                return .noWallpapersFound
            }
        }

        // A file that will not decode stays as it is; replacing it would drop whatever it holds.
        guard let existing = decodedPresets(in: destination) else { return .unreadable }
        guard let names = visibleEntries(of: source) else { return .unreadable }

        let known = Set(existing.map(\.id))
        let added = incoming.filter { !known.contains($0.id) }
        _ = copyEntries(named: names.filter { $0 != PresetStore.filename }, from: source, to: destination)
        if !added.isEmpty {
            do {
                try JSONEncoder().encode(existing + added)
                    .write(to: destination.appending(path: PresetStore.filename), options: .atomic)
            } catch {
                logger.error("Saving the imported wallpapers failed: \(error, privacy: .public)")
                return .unreadable
            }
        }

        record(incoming, from: source, in: destination, defaults: defaults, legacyRoot: legacyRoot)
        logger.notice("Imported \(added.count, privacy: .public) wallpapers alongside \(existing.count, privacy: .public) already here")
        return .imported(count: added.count)
    }

    /// Notes which of `incoming` are now in `destination`, images included.
    /// The offer to import only ends once all of them are.
    nonisolated private static func record(
        _ incoming: [SavedPreset], from source: URL, in destination: URL, defaults: UserDefaults, legacyRoot: URL
    ) {
        let fm = FileManager.default
        let here = Set((decodedPresets(in: destination) ?? []).map(\.id))
        let arrived = incoming.filter { preset in
            here.contains(preset.id)
                && ([preset.imageFilename] + preset.timeVariants.map(\.imageFilename)).allSatisfy { name in
                    // An image the earlier library had already lost cannot hold the import up.
                    fm.fileExists(atPath: destination.appending(path: name).path)
                        || !fm.fileExists(atPath: source.appending(path: name).path)
                }
        }

        let known = Set(defaults.stringArray(forKey: arrivedIDsKey) ?? [])
        defaults.set(known.union(arrived.map(\.id.uuidString)).sorted(), forKey: arrivedIDsKey)

        guard arrived.count == incoming.count else {
            logger.error("\(incoming.count - arrived.count, privacy: .public) wallpapers did not arrive")
            return
        }
        defaults.set(true, forKey: completedKey)
        if isSameFolder(source, legacyRoot) { defaults.set(true, forKey: verifiedKey) }
    }

    /// Copies every visible entry of `legacyRoot` into `destination`.
    /// Skips entirely when `destination` already holds a presets file.
    /// Throws nothing: an unreadable root is a no-op.
    @discardableResult
    nonisolated static func run(legacyRoot: URL, destination: URL) -> Outcome {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: destination.appending(path: PresetStore.filename).path) else {
            return .destinationAlreadyPopulated
        }

        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: legacyRoot.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .legacyMissing
        }

        guard let names = visibleEntries(of: legacyRoot) else {
            logger.notice("Legacy data directory is not readable; nothing migrated")
            return .legacyUnreadable
        }

        // The presets file lands last: until it exists the next attempt retries, so a crash mid-copy
        // cannot strand a library that points at images which never arrived.
        let ordered = names.filter { $0 != PresetStore.filename } + names.filter { $0 == PresetStore.filename }
        let result = copyEntries(named: ordered, from: legacyRoot, to: destination)

        logger.notice("Migrated \(result.copied, privacy: .public) legacy items, \(result.failed, privacy: .public) failed")
        return .migrated(copied: result.copied, failed: result.failed)
    }

    /// Names of everything in `root` bar dot files, sorted, or nil when it cannot be read.
    nonisolated private static func visibleEntries(of root: URL) -> [String]? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return nil }
        return entries.filter { !$0.hasPrefix(".") }.sorted()
    }

    /// Wallpapers recorded in `root`, or nil when there is no readable record.
    nonisolated private static func decodedPresets(in root: URL) -> [SavedPreset]? {
        guard let data = try? Data(contentsOf: root.appending(path: PresetStore.filename)) else { return nil }
        return try? JSONDecoder().decode([SavedPreset].self, from: data)
    }

    /// Copies each named entry into `destination`, creating it first.
    /// Reports how many are in place and how many failed.
    nonisolated private static func copyEntries(named names: [String], from source: URL, to destination: URL) -> (copied: Int, failed: Int) {
        let fm = FileManager.default
        if !fm.fileExists(atPath: destination.path) {
            try? fm.createDirectory(at: destination, withIntermediateDirectories: true)
        }

        var copied = 0
        var failed = 0
        for name in names {
            if copyEntry(named: name, from: source, to: destination) {
                copied += 1
            } else {
                failed += 1
            }
        }
        return (copied, failed)
    }

    /// Copies one entry and reports whether it is in place afterwards.
    /// A file already there is kept; a folder there is filled in.
    nonisolated private static func copyEntry(named name: String, from source: URL, to destination: URL) -> Bool {
        let fm = FileManager.default
        let origin = source.appending(path: name)
        let target = destination.appending(path: name)

        var targetIsFolder: ObjCBool = false
        if fm.fileExists(atPath: target.path, isDirectory: &targetIsFolder) {
            var originIsFolder: ObjCBool = false
            fm.fileExists(atPath: origin.path, isDirectory: &originIsFolder)
            guard targetIsFolder.boolValue, originIsFolder.boolValue else { return true }
            guard let names = visibleEntries(of: origin) else { return false }
            return copyEntries(named: names, from: origin, to: target).failed == 0
        }

        do {
            try fm.copyItem(at: origin, to: target)
            return true
        } catch {
            logger.error("Copying legacy item \(name, privacy: .public) failed: \(error, privacy: .public)")
            return false
        }
    }
}
