// SpreadPaper/Services/MacWallpapers.swift

import Foundation
import UniformTypeIdentifiers

/// One wallpaper Apple made that is on this Mac as a full-size image.
nonisolated struct MacWallpaper: Identifiable, Hashable, Sendable {
    /// Name as System Settings shows it, taken from the filename.
    let name: String

    /// The full-size image.
    let url: URL

    /// Apple's own small preview, or the image itself when there is none.
    let thumbnailURL: URL

    var id: URL { url }
}

/// Finds Apple's wallpapers on this Mac.
///
/// macOS ships a few as images and the rest as `.madesktop` placeholders. Picking one
/// of those in System Settings downloads its image into the user's Library. The sandbox
/// lets the app read the system folder; a read-only entitlement covers the other one.
nonisolated enum MacWallpapers {
    /// Images that come with macOS.
    static let systemFolder = URL(filePath: "/System/Library/Desktop Pictures", directoryHint: .isDirectory)

    /// Stills of the moving wallpapers that come with macOS, each in a folder of its own.
    static let stillsFolder = systemFolder.appending(path: ".wallpapers", directoryHint: .isDirectory)

    /// Small previews of every wallpaper, named after the full-size image.
    static let thumbnailFolder = systemFolder.appending(path: ".thumbnails", directoryHint: .isDirectory)

    /// Images macOS downloaded. Built from the account's home folder, because
    /// the sandbox points the usual home folder at the app's own container.
    static var downloadFolder: URL? {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
        return URL(filePath: String(cString: home), directoryHint: .isDirectory)
            .appending(path: "Library/Application Support/com.apple.mobileAssetDesktop", directoryHint: .isDirectory)
    }

    /// Wallpapers that can be used right now, by name. A folder that is missing
    /// or cannot be read adds nothing.
    static func available() -> [MacWallpaper] {
        available(
            in: [systemFolder, downloadFolder].compactMap { $0 },
            stills: stillsFolder,
            thumbnails: thumbnailFolder
        )
    }

    /// Image files directly inside `folders`, plus the one in each folder of `stills`
    /// that shares its folder's name: the others there are small previews.
    /// Sorted as Finder would. When a name turns up twice, the first one wins.
    static func available(in folders: [URL], stills: URL? = nil, thumbnails: URL) -> [MacWallpaper] {
        var files = folders.flatMap(contents(of:))
        if let stills {
            files += contents(of: stills).flatMap { folder in
                contents(of: folder).filter {
                    $0.deletingPathExtension().lastPathComponent == folder.lastPathComponent
                }
            }
        }

        var found: [String: MacWallpaper] = [:]
        for file in files where isImage(file) {
            let name = file.deletingPathExtension().lastPathComponent
            guard found[name] == nil else { continue }
            let thumbnail = thumbnails.appending(path: file.lastPathComponent)
            let hasThumbnail = FileManager.default.fileExists(atPath: thumbnail.path)
            found[name] = MacWallpaper(name: name, url: file, thumbnailURL: hasThumbnail ? thumbnail : file)
        }
        return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// What is directly inside a folder, or nothing when it cannot be read.
    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
    }

    /// True for a file whose extension names an image. The placeholders do not.
    private static func isImage(_ file: URL) -> Bool {
        UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) ?? false
    }
}
