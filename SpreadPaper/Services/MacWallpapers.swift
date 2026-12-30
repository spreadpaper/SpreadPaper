// SpreadPaper/Services/MacWallpapers.swift

import CoreGraphics
import Foundation
import UniformTypeIdentifiers

/// One wallpaper Apple made that is on this Mac at full size.
nonisolated struct MacWallpaper: Identifiable, Hashable, Sendable {
    /// Name as System Settings shows it.
    let name: String

    /// The full-size image, or the video of a moving wallpaper.
    let url: URL

    /// Apple's own small preview, or the file itself when there is none.
    let thumbnailURL: URL

    /// True for a moving wallpaper, which is used as a still.
    var isVideo = false

    var id: URL { url }

    /// Small picture for the picker. A moving wallpaper shows the frame that gets used.
    func thumbnail(maxPixelSize: Int) async -> CGImage? {
        isVideo
            ? await VideoStill.frame(of: url, maxPixelSize: maxPixelSize)
            : ThumbnailRenderer.thumbnail(for: thumbnailURL, maxPixelSize: maxPixelSize, flipped: false)
    }

    /// Image file to spread, or nil when a video cannot be read.
    func imageFile() async -> URL? {
        isVideo ? await VideoStill.file(for: url, named: name) : url
    }
}

/// The part of Apple's `entries.json` that names each video.
private nonisolated struct VideoManifest: Decodable {
    let assets: [VideoManifestAsset]
}

private nonisolated struct VideoManifestAsset: Decodable {
    let id: String?
    let accessibilityLabel: String?
}

/// Finds Apple's wallpapers on this Mac. macOS keeps them in four places:
///
/// - `Desktop Pictures` holds images, and `.madesktop` placeholders for the rest. Picking
///   a placeholder in System Settings downloads its image into the user's Library.
/// - Moving landscapes are videos named after an ID, with their names in a manifest.
/// - Tahoe is a light and a dark image inside a system extension.
/// - Sequoia and Macintosh are drawn by code, so there is no picture of them to use.
///
/// The sandbox lets the app read the system folders; read-only entitlements cover the
/// two in the user's Library. A folder that is missing on some macOS adds nothing.
nonisolated enum MacWallpapers {
    /// Images that come with macOS.
    static let systemFolder = URL(filePath: "/System/Library/Desktop Pictures", directoryHint: .isDirectory)

    /// Stills of the moving wallpapers that come with macOS, each in a folder of its own.
    static let stillsFolder = systemFolder.appending(path: ".wallpapers", directoryHint: .isDirectory)

    /// Small previews of every wallpaper, named after the full-size image.
    static let thumbnailFolder = systemFolder.appending(path: ".thumbnails", directoryHint: .isDirectory)

    /// Where the extensions that draw some wallpapers live.
    static let extensionsFolder = URL(filePath: "/System/Library/ExtensionKit/Extensions", directoryHint: .isDirectory)

    /// Where macOS 15 keeps its videos, in one folder per quality.
    private static let sharedVideosFolder = URL(
        filePath: "/Library/Application Support/com.apple.idleassetsd/Customer", directoryHint: .isDirectory
    )

    /// Images macOS downloaded.
    static var downloadFolder: URL? { userLibraryFolder("com.apple.mobileAssetDesktop") }

    /// Videos macOS downloaded, with their manifest.
    private static var aerialsFolder: URL? { userLibraryFolder("com.apple.wallpaper/aerials") }

    /// A folder in the user's Application Support. Built from the account's home folder,
    /// because the sandbox points the usual home folder at the app's own container.
    private static func userLibraryFolder(_ path: String) -> URL? {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return nil }
        return URL(filePath: String(cString: home), directoryHint: .isDirectory)
            .appending(path: "Library/Application Support/\(path)", directoryHint: .isDirectory)
    }

    /// Wallpapers that can be used right now, by name.
    static func available() -> [MacWallpaper] {
        let images = available(
            in: [systemFolder, downloadFolder].compactMap { $0 },
            stills: stillsFolder,
            thumbnails: thumbnailFolder
        )
        // The best quality first: "4K" sorts after "2K".
        let shared = contents(of: sharedVideosFolder)
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        let manifests = [
            aerialsFolder?.appending(path: "manifest/entries.json"),
            extensionsFolder.appending(path: "WallpaperAerialsExtension.appex/Contents/Resources/entries.json"),
            sharedVideosFolder.appending(path: "entries.json"),
        ]
        let moving = videos(
            in: [aerialsFolder?.appending(path: "videos", directoryHint: .isDirectory)].compactMap { $0 } + shared,
            manifests: manifests.compactMap { $0 }
        )
        return merged(images, pairs(inExtensions: extensionsFolder), moving)
    }

    /// One list out of several, sorted as Finder would. A video gives way to
    /// an image of the same name, which is a still of the same scene.
    static func merged(_ images: [MacWallpaper], _ pairs: [MacWallpaper], _ videos: [MacWallpaper]) -> [MacWallpaper] {
        let stills = images + pairs
        let names = Set(stills.map(\.name))
        return (stills + videos.filter { !names.contains($0.name) })
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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

    /// Full-size light and dark images inside the wallpaper extensions, such as
    /// `TahoeLight` and `TahoeDark`. The extension's own name says nothing about the
    /// wallpaper, so the pair is recognised by its filenames and its size.
    static func pairs(inExtensions folder: URL) -> [MacWallpaper] {
        contents(of: folder)
            .filter { $0.pathExtension == "appex" && $0.lastPathComponent.contains("Wallpaper") }
            .flatMap { bundle -> [MacWallpaper] in
                let images = contents(of: bundle.appending(path: "Contents/Resources", directoryHint: .isDirectory))
                    .filter(isImage)
                let names = Set(images.map { $0.deletingPathExtension().lastPathComponent })
                return images.compactMap { file -> MacWallpaper? in
                    let name = file.deletingPathExtension().lastPathComponent
                    for (half, other) in [("Light", "Dark"), ("Dark", "Light")] where name.hasSuffix(half) {
                        let base = name.dropLast(half.count).trimmingCharacters(in: .whitespaces)
                        guard !base.isEmpty,
                              names.contains(String(name.dropLast(half.count)) + other),
                              let size = ThumbnailRenderer.pixelSize(of: file),
                              max(size.width, size.height) >= 1920 else { return nil }
                        return MacWallpaper(name: "\(base) \(half)", url: file, thumbnailURL: file)
                    }
                    return nil
                }
            }
    }

    /// Videos inside `folders`, named by the first manifest that knows their ID.
    /// A video found twice is listed once, from the first folder. One that no
    /// manifest names is left out, because nobody could tell what it is.
    static func videos(in folders: [URL], manifests: [URL]) -> [MacWallpaper] {
        let files = folders.flatMap(contents(of:)).filter { $0.pathExtension.lowercased() == "mov" }
        guard !files.isEmpty else { return [] }

        let names = manifests.reduce(into: [String: String]()) { names, manifest in
            names.merge(videoNames(in: manifest)) { first, _ in first }
        }
        var seen: Set<String> = []
        return files.compactMap { file in
            let id = file.deletingPathExtension().lastPathComponent
            guard let name = names[id], seen.insert(id).inserted else { return nil }
            return MacWallpaper(name: name, url: file, thumbnailURL: file, isVideo: true)
        }
    }

    /// Video names by ID. Entries without a name are skipped, so one odd entry
    /// does not cost the rest.
    private static func videoNames(in manifest: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: manifest),
              let decoded = try? JSONDecoder().decode(VideoManifest.self, from: data) else { return [:] }
        return decoded.assets.reduce(into: [:]) { names, asset in
            guard let id = asset.id, let name = asset.accessibilityLabel, !name.isEmpty else { return }
            names[id] = name
        }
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
