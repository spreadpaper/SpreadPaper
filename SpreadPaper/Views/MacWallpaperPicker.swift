// SpreadPaper/Views/MacWallpaperPicker.swift

import AppKit
import SwiftUI

/// Overlay with Apple's wallpapers that are on this Mac. Picking one hands its file on.
struct MacWallpaperPicker: View {
    let onCancel: () -> Void
    let onPick: (URL) -> Void

    /// Nil until the folders have been read.
    @State private var wallpapers: [MacWallpaper]?
    @Environment(\.openURL) private var openURL

    private static let wallpaperSettings = URL(
        string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension"
    )!

    var body: some View {
        ZStack {
            Color.cdOverlayScrim
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            card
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

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: CoolDarkMetrics.labelGap) {
                Text("Use a macOS wallpaper")
                    .font(.cd(.title3, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text("Spread one of Apple's wallpapers across your displays. Missing one? Pick it in System Settings first, so macOS downloads it.")
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            content
                .frame(height: 340)

            HStack(spacing: 8) {
                Button("Get more in System Settings") { openURL(Self.wallpaperSettings) }
                    .buttonStyle(CoolDarkButtonStyle(size: .compact))
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(CoolDarkButtonStyle(size: .compact))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(CoolDarkMetrics.dialogPadding)
        .frame(width: 600)
        .background(Color.cdBgSecondary)
        .clipShape(RoundedRectangle(cornerRadius: CoolDarkMetrics.dialogCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: CoolDarkMetrics.dialogCornerRadius)
                .stroke(Color.cdBorder, lineWidth: 1)
        )
        .shadow(color: .cdShadowStrong, radius: 80, y: 30)
    }

    @ViewBuilder
    private var content: some View {
        if let wallpapers, wallpapers.isEmpty {
            Text("No macOS wallpapers on this Mac yet.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let wallpapers {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                    ForEach(wallpapers) { wallpaper in
                        MacWallpaperTile(wallpaper: wallpaper) { onPick(wallpaper.url) }
                    }
                }
                .padding(2)
            }
        } else {
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Reads the folders off the main actor.
    private func load() async {
        wallpapers = await Task.detached { MacWallpapers.available() }.value
    }
}

/// One wallpaper with its name underneath.
private struct MacWallpaperTile: View {
    let wallpaper: MacWallpaper
    let onPick: () -> Void

    @State private var thumbnail: CGImage?
    @State private var hovering = false

    var body: some View {
        Button(action: onPick) {
            VStack(spacing: 6) {
                Color.cdBgElevated
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay {
                        if let thumbnail {
                            Image(decorative: thumbnail, scale: 1)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius)
                            .stroke(hovering ? Color.cdAccent : Color.cdBorder, lineWidth: hovering ? 2 : 1)
                    )
                Text(wallpaper.name)
                    .font(.cd(.callout))
                    .foregroundStyle(hovering ? Color.cdTextPrimary : Color.cdTextSecondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .task(id: wallpaper.thumbnailURL) {
            let url = wallpaper.thumbnailURL
            thumbnail = await Task.detached {
                ThumbnailRenderer.thumbnail(for: url, maxPixelSize: 480, flipped: false)
            }.value
        }
    }
}
