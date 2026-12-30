// SpreadPaper/Views/MacWallpaperPicker.swift

import AppKit
import SwiftUI

/// Overlay with Apple's wallpapers that are on this Mac. Picking one hands its file on.
struct MacWallpaperPicker: View {
    let onCancel: () -> Void
    let onPick: (URL) -> Void

    /// Nil until the folders have been read.
    @State private var wallpapers: [MacWallpaper]?
    /// Name of a wallpaper whose file could not be read.
    @State private var unreadable: String?
    @Environment(\.openURL) private var openURL

    private static let wallpaperSettings = URL(
        string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
    )!

    var body: some View {
        PickerOverlay(onClose: onCancel) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    PickerHeading(eyebrow: "From your Mac", title: "Use a macOS wallpaper.")
                    Text("These are on your Mac, ready to spread across your displays. Missing one? Pick it in System Settings first, so macOS downloads it. Sequoia and Macintosh can't be spread, because macOS draws them live and has no picture of them.")
                        .font(.cd(.body))
                        .foregroundStyle(Color.cdTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 32)
                .padding(.top, 28)
                .padding(.bottom, 10)

                content
                    .frame(maxHeight: .infinity)

                HStack(spacing: 10) {
                    Button("Get more in System Settings") { openURL(Self.wallpaperSettings) }
                        .buttonStyle(CoolDarkButtonStyle())
                    if let unreadable {
                        Text("Couldn't open \(unreadable). Pick it again in System Settings, then try once more.")
                            .font(.cd(.callout))
                            .foregroundStyle(Color.cdTextSecondary)
                    }
                    Spacer()
                    Button("Cancel", action: onCancel)
                        .buttonStyle(CoolDarkButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 18)
                .overlay(alignment: .top) { Rectangle().fill(Color.cdBorder).frame(height: 1) }
            }
        }
        .task {
            await load()
            // Someone who went to System Settings for another one finds it here on the way back.
            let returns = NotificationCenter.default
                .notifications(named: NSApplication.didBecomeActiveNotification)
                .map { _ in () }
            for await _ in returns { await load() }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let wallpapers, wallpapers.isEmpty {
            Text("No macOS wallpapers on this Mac yet.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let wallpapers {
            // Measured outside the scroll view, so a scroll bar that takes up room does not push the grid off centre.
            GeometryReader { geo in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                        ForEach(wallpapers) { wallpaper in
                            MacWallpaperTile(wallpaper: wallpaper) { pick(wallpaper) }
                        }
                    }
                    .frame(width: max(geo.size.width - 64, 0))
                    .padding(.leading, 32)
                    .padding(.top, PickerScroll.topFade)
                    .padding(.bottom, PickerScroll.bottomFade)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .softScrollEdges()
            }
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Hands on the image. A moving wallpaper takes a moment, for its still to be made.
    private func pick(_ wallpaper: MacWallpaper) {
        Task {
            if let file = await Task.detached(operation: { await wallpaper.imageFile() }).value {
                onPick(file)
            } else {
                unreadable = wallpaper.name
            }
        }
    }

    /// Reads the folders off the main actor.
    private func load() async {
        wallpapers = await Task.detached { MacWallpapers.available() }.value
    }
}

/// One wallpaper, named under the pointer.
private struct MacWallpaperTile: View {
    let wallpaper: MacWallpaper
    let onPick: () -> Void

    @State private var thumbnail: CGImage?
    @State private var failed = false

    var body: some View {
        PickerTile(
            image: thumbnail,
            title: wallpaper.name,
            detail: wallpaper.isVideo ? "Still from a moving wallpaper" : "macOS",
            failed: failed,
            onPick: onPick
        )
            .aspectRatio(16 / 10, contentMode: .fit)
            .task(id: wallpaper.id) {
                let picture = await Task.detached { await wallpaper.thumbnail(maxPixelSize: 640) }.value
                guard !Task.isCancelled else { return }
                thumbnail = picture
                failed = picture == nil
            }
    }
}
