import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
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
        #expect(MacWallpapers.pairs(inExtensions: gone).isEmpty)
        #expect(MacWallpapers.videos(in: [gone], manifests: [gone]).isEmpty)
    }

    @Test func aLightAndDarkImageInAnExtensionAreBothOffered() throws {
        let extensions = try folder([])
        try writeImages(["TahoeLight", "TahoeDark"], width: 1920, inExtension: "NeptuneOneWallpaper", of: extensions)
        // Small previews, half a pair, and an extension that has nothing to do with wallpaper.
        try writeImages(["PreviewLight", "PreviewDark"], width: 214, inExtension: "WallpaperSequoiaExtension", of: extensions)
        try writeImages(["LonelyLight"], width: 1920, inExtension: "WallpaperOther", of: extensions)
        try writeImages(["IconLight", "IconDark"], width: 1920, inExtension: "Clock", of: extensions)
        let found = MacWallpapers.pairs(inExtensions: extensions).map(\.name)
        #expect(found.sorted() == ["Tahoe Dark", "Tahoe Light"])
    }

    @Test func aDownloadedVideoTakesItsNameFromTheManifest() throws {
        let best = try folder(["A.mov", "unknown.mov", "notes.txt"])
        let lesser = try folder(["A.mov", "B.mov"])
        let manifest = try folder([]).appending(path: "entries.json")
        try Data(#"{"assets": [{"id": "A", "accessibilityLabel": "Tahoe Day"}, {"id": "C"}, {"id": "B", "accessibilityLabel": "Goa Beaches"}]}"#.utf8)
            .write(to: manifest)
        let found = MacWallpapers.videos(in: [best, lesser], manifests: [manifest])
        #expect(Set(found.map(\.name)) == ["Tahoe Day", "Goa Beaches"])
        #expect(found.count == 2)
        #expect(found.allSatisfy { $0.isVideo })
        #expect(found.first { $0.name == "Tahoe Day" }?.url.deletingLastPathComponent().lastPathComponent == best.lastPathComponent)
    }

    @Test func aVideoGivesWayToAnImageOfTheSameName() {
        let still = MacWallpaper(name: "Sonoma Horizon", url: URL(filePath: "/a.heic"), thumbnailURL: URL(filePath: "/a.heic"))
        let same = MacWallpaper(name: "Sonoma Horizon", url: URL(filePath: "/a.mov"), thumbnailURL: URL(filePath: "/a.mov"), isVideo: true)
        let other = MacWallpaper(name: "Goa Beaches", url: URL(filePath: "/b.mov"), thumbnailURL: URL(filePath: "/b.mov"), isVideo: true)
        #expect(MacWallpapers.merged([still], [], [same, other]) == [other, still])
    }

    @Test func aMovingWallpaperBecomesAFullSizeStill() async throws {
        let video = try folder([]).appending(path: "A.mov")
        try await writeVideo(to: video, size: CGSize(width: 640, height: 360))
        let wallpaper = MacWallpaper(name: "Tahoe Day", url: video, thumbnailURL: video, isVideo: true)
        let small = try #require(await wallpaper.thumbnail(maxPixelSize: 64))
        #expect(max(small.width, small.height) <= 64)

        let cache = try folder([])
        let still = try #require(await VideoStill.file(for: video, named: "Tahoe Day", in: cache))
        #expect(still.lastPathComponent == "Tahoe Day.heic")
        #expect(ThumbnailRenderer.pixelSize(of: still) == CGSize(width: 640, height: 360))
        #expect(await VideoStill.file(for: video, named: "Tahoe Day", in: cache) == still)
    }

    @Test func aBrokenVideoGivesNoStill() async throws {
        let video = try folder(["A.mov"]).appending(path: "A.mov")
        #expect(await VideoStill.file(for: video, named: "A", in: try folder([])) == nil)
    }

    /// Writes plain PNGs of the given width into an extension's resources.
    private func writeImages(_ names: [String], width: Int, inExtension bundle: String, of folder: URL) throws {
        let resources = folder.appending(path: "\(bundle).appex/Contents/Resources", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let context = try #require(CGContext(
            data: nil, width: width, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        let image = try #require(context.makeImage())
        for name in names {
            let file = resources.appending(path: "\(name).png")
            let destination = try #require(CGImageDestinationCreateWithURL(
                file as CFURL, UTType.png.identifier as CFString, 1, nil
            ))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
    }

    /// Writes a one-frame video.
    private func writeVideo(to url: URL, size: CGSize) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, nil, &buffer)
        #expect(adaptor.append(try #require(buffer), withPresentationTime: .zero))
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 30))
        await writer.finishWriting()
        #expect(writer.status == .completed)
    }
}
