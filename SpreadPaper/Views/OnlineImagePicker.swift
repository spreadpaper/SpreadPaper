// SpreadPaper/Views/OnlineImagePicker.swift

import SwiftUI

/// Overlay that searches free photos online. Picking one downloads it and hands its file on.
struct OnlineImagePicker: View {
    /// Width in points of all displays together, which sets how large a photo has to be.
    let canvasWidth: CGFloat
    let onCancel: () -> Void
    let onPick: (URL) -> Void

    /// Everything that starts a new search when it changes.
    private struct Request: Equatable {
        var query = ""
        var providerID = ImageProviders.all[0].id
    }

    @State private var search = ImageSearch()
    @State private var request = Request()
    @State private var downloading: OnlineImage?
    @State private var downloadTask: Task<Void, Never>?
    @State private var downloadFailed = false
    @FocusState private var searchFocused: Bool

    private var provider: any ImageProvider {
        ImageProviders.all.first { $0.id == request.providerID } ?? ImageProviders.all[0]
    }

    private var minimumWidth: Int { ImageSearch.minimumWidth(forCanvas: canvasWidth) }

    var body: some View {
        ZStack {
            Color.cdOverlayScrim
                .background(.ultraThinMaterial)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            card
        }
        .task(id: request) {
            // Waits for a pause in the typing, so a word is one search.
            if !request.query.isEmpty {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
            }
            search.start(request.query, minimumWidth: minimumWidth, provider: provider)
        }
        // Runs after the field is attached.
        .task { searchFocused = true }
        .onDisappear {
            search.cancel()
            downloadTask?.cancel()
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: CoolDarkMetrics.labelGap) {
                Text("Find a photo online")
                    .font(.cd(.title3, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text("Free photos from \(provider.name), at least \(minimumWidth) pixels wide so they suit your displays.")
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                searchField
                if ImageProviders.all.count > 1 {
                    Picker("Source", selection: $request.providerID) {
                        ForEach(ImageProviders.all, id: \.id) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }

            results
                .frame(height: 380)

            HStack(spacing: 8) {
                Text(downloadFailed
                    ? "The photo couldn't be downloaded. Try again, or pick another one."
                    : "\(provider.name) sees what you search for.")
                    .font(.cd(.callout))
                    .foregroundStyle(downloadFailed ? Color.cdDanger : Color.cdTextTertiary)
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(CoolDarkButtonStyle(size: .compact))
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(CoolDarkMetrics.dialogPadding)
        .frame(width: 720)
        .background(Color.cdBgSecondary)
        .clipShape(RoundedRectangle(cornerRadius: CoolDarkMetrics.dialogCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: CoolDarkMetrics.dialogCornerRadius)
                .stroke(Color.cdBorder, lineWidth: 1)
        )
        .shadow(color: .cdShadowStrong, radius: 80, y: 30)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(glyph: .phosphorMagnifyingGlass)
                .cdIcon(Color.cdTextTertiary, size: 14)
            TextField("Mountains, city at night, space", text: $request.query)
                .accessibilityLabel("Search photos")
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextPrimary)
        }
        .padding(.horizontal, CoolDarkMetrics.fieldTextInset)
        .frame(minHeight: CoolDarkMetrics.fieldHeight)
        .background(Color.cdBgPrimary)
        .clipShape(RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius)
                .stroke(searchFocused ? Color.cdAccent : Color.cdBorder, lineWidth: 1)
        )
    }

    // MARK: - Results

    private var results: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 14) {
                ForEach(search.images) { image in
                    OnlineImageTile(image: image, isDownloading: downloading == image) { pick(image) }
                        .disabled(downloading != nil)
                        .onAppear { search.loadMore(after: image) }
                }
            }
            .padding(2)

            status
                .frame(maxWidth: .infinity, minHeight: search.images.isEmpty ? 340 : 60)
        }
        // A new search starts at the top again.
        .id(request)
    }

    /// What stands under the photos, or in their place while there are none.
    @ViewBuilder
    private var status: some View {
        switch search.phase {
        case .loading:
            ProgressView()
                .controlSize(.small)
        case .failed(let message):
            VStack(spacing: 10) {
                Text(message)
                    .font(.cd(.body))
                    .foregroundStyle(Color.cdTextSecondary)
                Button("Try again") { search.retry() }
                    .buttonStyle(CoolDarkButtonStyle(size: .compact))
            }
        case .finished where search.images.isEmpty:
            Text("No photos this large. Try another word, or the English one.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
        case .idle, .finished:
            EmptyView()
        }
    }

    /// Downloads the photo, then hands over the file. Closing the picker stops it.
    private func pick(_ image: OnlineImage) {
        guard downloading == nil else { return }
        downloading = image
        downloadFailed = false
        downloadTask = Task {
            let file = try? await OnlineImageLoader.download(image)
            guard !Task.isCancelled else { return }
            downloading = nil
            if let file {
                onPick(file)
            } else {
                downloadFailed = true
            }
        }
    }
}

/// One photo with its size, and under it the title and who made it.
private struct OnlineImageTile: View {
    let image: OnlineImage
    let isDownloading: Bool
    let onPick: () -> Void

    @State private var thumbnail: CGImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HoverReader { hovering in
                Button(action: onPick) { photo(hovering: hovering) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Use \(image.title), \(image.width) by \(image.height) pixels")
            }
            Text(image.title)
                .font(.cd(.callout))
                .foregroundStyle(Color.cdTextSecondary)
                .lineLimit(1)
            Link(image.credit, destination: image.pageURL)
                .font(.cd(.subheadline))
                .foregroundStyle(Color.cdTextTertiary)
                .lineLimit(1)
                .pointerStyle(.link)
        }
        // Only tiles on screen exist, so scrolling past one stops its download.
        .task(id: image.thumbnailURL) {
            thumbnail = await OnlineImageLoader.thumbnail(image.thumbnailURL)
        }
    }

    private func photo(hovering: Bool) -> some View {
        Color.cdBgElevated
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Text(verbatim: "\(image.width)×\(image.height)")
                    .font(.cd(.subheadline, .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color.cdTextPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.cdOverlayScrim, in: RoundedRectangle(cornerRadius: 4))
                    .padding(5)
            }
            .overlay {
                if isDownloading {
                    ZStack {
                        Color.cdOverlayScrim
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: CoolDarkMetrics.controlCornerRadius)
                    .stroke(hovering ? Color.cdAccent : Color.cdBorder, lineWidth: hovering ? 2 : 1)
            )
            .contentShape(Rectangle())
    }
}
