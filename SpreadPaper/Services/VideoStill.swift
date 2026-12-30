// SpreadPaper/Services/VideoStill.swift

import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Turns a moving macOS wallpaper into a picture that can be spread: its first frame.
/// The picker shows that same frame, so what someone clicks is what they get.
nonisolated enum VideoStill {
    /// Where stills are kept. The editor reads one again when the wallpaper is saved.
    static let folder = URL.cachesDirectory.appending(path: "VideoStills", directoryHint: .isDirectory)

    /// First frame of the video, its longest side capped at `maxPixelSize` when given.
    /// Returns nil when the file is missing or not a video.
    static func frame(of video: URL, maxPixelSize: Int? = nil) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: video))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        if let maxPixelSize {
            generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        }
        return try? await generator.image(at: .zero).image
    }

    /// Full-size still of the video as an image file called `name`, made once and reused.
    /// Each video has a folder of its own, because two can share a name.
    static func file(for video: URL, named name: String, in folder: URL = folder) async -> URL? {
        let id = video.deletingPathExtension().lastPathComponent
        let home = folder.appending(path: id, directoryHint: .isDirectory)
        let file = home.appending(path: "\(name.replacingOccurrences(of: "/", with: "-")).heic")
        if FileManager.default.fileExists(atPath: file.path) { return file }

        guard let image = await frame(of: video) else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.heic.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination, image, [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        do {
            try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
            try (data as Data).write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }
}
