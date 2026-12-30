import Foundation
import Testing
@testable import SpreadPaper

/// Issue #161: Apple's wallpapers that are on this Mac can be picked in the app.
struct MacWallpapersTests {
    /// A throwaway folder holding empty files with the given names.
    private func folder(_ names: [String]) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "MacWallpapersTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for name in names {
            try Data().write(to: url.appending(path: name))
        }
        return url
    }

    @Test func placeholdersAndHiddenFilesAreLeftOut() throws {
        let system = try folder(["Sonoma.heic", "Big Sur.madesktop", ".hidden.heic", ".orderedPictures.plist"])
        let found = MacWallpapers.available(in: [system], thumbnails: try folder([]))
        #expect(found.map(\.name) == ["Sonoma"])
    }

    @Test func downloadedWallpapersJoinTheOnesThatShipInNameOrder() throws {
        let system = try folder(["Sonoma.heic", "iMac Blue.heic"])
        let downloads = try folder(["Big Sur.heic", "Sonoma.heic"])
        let found = MacWallpapers.available(in: [system, downloads], thumbnails: try folder([]))
        #expect(found.map(\.name) == ["Big Sur", "iMac Blue", "Sonoma"])
        #expect(found.last?.url.deletingLastPathComponent().lastPathComponent == system.lastPathComponent)
    }

    @Test func theSmallPreviewIsUsedWhenThereIsOne() throws {
        let system = try folder(["Sonoma.heic", "Tree.heic"])
        let previews = try folder(["Sonoma.heic"])
        let found = MacWallpapers.available(in: [system], thumbnails: previews)
        #expect(found.first?.thumbnailURL.deletingLastPathComponent().lastPathComponent == previews.lastPathComponent)
        #expect(found.last?.thumbnailURL == found.last?.url)
    }

    @Test func onlyTheStillNamedAfterItsFolderIsOffered() throws {
        let stills = try folder([])
        let horizon = stills.appending(path: "Sonoma Horizon", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: horizon, withIntermediateDirectories: true)
        for name in ["Sonoma Horizon.heic", "Sonoma Horizon Thumbnail.png", "Sonoma Horizon Thumbnail@2x.png"] {
            try Data().write(to: horizon.appending(path: name))
        }
        let found = MacWallpapers.available(in: [], stills: stills, thumbnails: try folder([]))
        #expect(found.map(\.name) == ["Sonoma Horizon"])
    }

    @Test func aMissingFolderAddsNothing() throws {
        let gone = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        #expect(MacWallpapers.available(in: [gone], thumbnails: gone).isEmpty)
    }
}
