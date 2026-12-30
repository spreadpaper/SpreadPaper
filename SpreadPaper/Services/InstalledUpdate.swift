import Foundation

/// The version of the app on disk, which runs ahead of this process once the user puts a
/// newer copy in its place. macOS then keeps showing the old process: opening the app
/// again only brings that one forward, so it has to restart itself.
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

    /// The version waiting for a restart: the one on disk, when it is newer than the one running.
    static func waiting(onDisk: String?, running: String) -> String? {
        guard let onDisk, let new = SemanticVersion(onDisk), let old = SemanticVersion(running), new > old else {
            return nil
        }
        return onDisk
    }

    /// The version to confirm on this launch, or nil when nothing was updated.
    /// Versions before 1.15 did not store what ran last, so there a finished wizard tells
    /// an update from a fresh install.
    static func completed(running: String, lastRun: String?, hasCompletedWizard: Bool) -> String? {
        guard let lastRun else { return hasCompletedWizard ? running : nil }
        return waiting(onDisk: running, running: lastRun)
    }

    /// True when Homebrew installed the app, so its own command should update it.
    static func isFromHomebrew(folders: [URL] = homebrewFolders) -> Bool {
        folders.contains { FileManager.default.fileExists(atPath: $0.path) }
    }
}
