import Foundation

/// A copy of the app on this Mac.
nonisolated struct InstalledCopy: Equatable, Sendable {
    let url: URL
    let version: String
}

/// Finds a newer copy of the app than the one running. Homebrew can replace the app while it
/// is open, and Spotlight or Siri can open an older copy left in another folder. Either way
/// the user updated and still sees the old version.
nonisolated enum InstalledUpdate {
    /// Homebrew's folder for this cask, on Apple silicon and on Intel.
    static let homebrewFolders = [
        URL(filePath: "/opt/homebrew/Caskroom/spreadpaper"),
        URL(filePath: "/usr/local/Caskroom/spreadpaper"),
    ]

    /// Version written in the bundle at `url` right now, or nil when there is none to read.
    /// `Bundle` keeps the Info.plist it loaded at launch, so the file is read directly.
    static func version(ofAppAt url: URL) -> String? {
        guard let data = try? Data(contentsOf: url.appending(path: "Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return plist["CFBundleShortVersionString"] as? String
    }

    /// The newest copy among `urls` that is newer than the running version, or nil.
    /// A copy on a mounted disk image or in the Trash is not installed, so it doesn't count.
    /// The sandbox can read apps in Applications but not in the user's own folders, so a
    /// newer copy there goes unnoticed.
    static func newerCopy(among urls: [URL], running: String) -> InstalledCopy? {
        urls.filter { !$0.path.hasPrefix("/Volumes/") && !$0.pathComponents.contains(".Trash") }
            .compactMap { url in version(ofAppAt: url).map { InstalledCopy(url: url, version: $0) } }
            .filter { isNewer($0.version, than: running) }
            .max { isNewer($1.version, than: $0.version) }
    }

    /// True when both parse as semver and `version` sorts above `other`.
    private static func isNewer(_ version: String, than other: String) -> Bool {
        guard let version = SemanticVersion(version), let other = SemanticVersion(other) else { return false }
        return version > other
    }

    /// The version to confirm on this launch, or nil when nothing was updated.
    /// Versions before 1.15 did not store what ran last, so there a finished wizard tells
    /// an update from a fresh install.
    static func completed(running: String, lastRun: String?, hasCompletedWizard: Bool) -> String? {
        guard let lastRun else { return hasCompletedWizard ? running : nil }
        return isNewer(running, than: lastRun) ? running : nil
    }

    /// True when Homebrew installed the running version, so its own command should update it.
    /// It keeps a folder per installed version. One left from before the user moved to the
    /// DMG names an older version, and those people should keep using the DMG.
    static func isFromHomebrew(running: String, folders: [URL] = homebrewFolders) -> Bool {
        folders.contains { FileManager.default.fileExists(atPath: $0.appending(path: running).path) }
    }
}
