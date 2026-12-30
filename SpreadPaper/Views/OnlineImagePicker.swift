// SpreadPaper/Views/OnlineImagePicker.swift

import SwiftUI

/// Overlay that searches free photos online. A click shows the photo spread over
/// the user's own displays; only choosing it there downloads the original.
struct OnlineImagePicker: View {
    /// Frames of the displays in AppKit's coordinates, y pointing up.
    let displays: [CGRect]
    let onCancel: () -> Void
    let onPick: (URL) -> Void

    /// Everything that starts a new search when it changes.
    private struct Request: Hashable {
        var query = ""
        var providerID = ImageProviders.all[0].id
        /// Typing may go on; a suggestion is complete at once.
        var isTyped = false
    }

    @State private var search = ImageSearch()
    @State private var request = Request()
    @State private var previewed: OnlineImage?
    @State private var scroll = ScrollPosition()
    /// Goes up when the user asks for the thumbnails that did not load.
    @State private var reloads = 0
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let margin: CGFloat = 32
    private static let spacing: CGFloat = 14
    private static let rowHeight: CGFloat = 190

    /// One click away for whoever has no search in mind.
    private static let suggestions = ["Mountains", "Ocean", "Night sky", "City at night", "Forest", "Desert", "Aurora"]

    private var provider: any ImageProvider {
        ImageProviders.all.first { $0.id == request.providerID } ?? ImageProviders.all[0]
    }

    private var minimumWidth: Int {
        ImageSearch.minimumWidth(forCanvas: displays.reduce(CGRect.null) { $0.union($1) }.size)
    }

    var body: some View {
        PickerOverlay(onClose: onCancel) {
            ZStack {
                browser
                    .scaleEffect(previewed != nil && !reduceMotion ? 0.96 : 1)
                    .opacity(previewed == nil ? 1 : 0)
                    .allowsHitTesting(previewed == nil)
                    .accessibilityHidden(previewed != nil)

                if let previewed {
                    OnlineImagePreview(
                        image: previewed,
                        displays: displays,
                        hasPrevious: previewed != search.images.first,
                        hasNext: previewed != search.images.last,
                        onStep: step,
                        onBack: { show(nil) },
                        onPick: { file in
                            let provider = provider
                            Task { await provider.reportUse(of: previewed) }
                            onPick(file)
                        }
                    )
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.04)))
                }
            }
        }
        .background {
            // Escape leaves the preview first, and the picker after that.
            Button("Cancel") { previewed == nil ? onCancel() : show(nil) }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .task(id: request) {
            // Waits for a pause in the typing, so a word is one search.
            if request.isTyped, !request.query.isEmpty {
                // One Latin letter matches everything; one Chinese character can be a word.
                if request.query.count == 1, request.query.allSatisfy(\.isASCII) { return }
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
            }
            scroll.scrollTo(edge: .top)
            search.start(request.query, minimumWidth: minimumWidth, provider: provider)
        }
        // Runs after the field is attached.
        .task { searchFocused = true }
        .onDisappear { search.cancel() }
    }

    private func show(_ image: OnlineImage?) {
        searchFocused = false
        withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.42)) { previewed = image }
    }

    /// Moves the preview along the results, fetching more as it nears the end.
    private func step(_ delta: Int) {
        guard let previewed, let index = search.images.firstIndex(of: previewed),
              search.images.indices.contains(index + delta) else { return }
        let next = search.images[index + delta]
        search.loadMore(after: next)
        withAnimation(.easeInOut(duration: 0.3)) { self.previewed = next }
    }

    // MARK: - Browser

    private var browser: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                PickerHeading(eyebrow: "Free photos", title: "Find your next wallpaper.")
                HStack(spacing: 10) {
                    searchField
                    if ImageProviders.all.count > 1 {
                        Picker("Source", selection: $request.providerID) {
                            ForEach(ImageProviders.all, id: \.id) { Text($0.name).tag($0.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
                suggestionRow
            }
            .padding(.horizontal, Self.margin)
            .padding(.top, 28)
            .padding(.bottom, 10)

            GeometryReader { geo in
                results(width: geo.size.width - Self.margin * 2, height: geo.size.height)
            }

            footer
        }
    }

    private var typedQuery: Binding<String> {
        Binding {
            request.query
        } set: { text in
            guard text != request.query else { return }
            request.query = text
            request.isTyped = true
        }
    }

    private var searchField: some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        return HStack(spacing: 10) {
            Image(glyph: .phosphorMagnifyingGlass)
                .cdIcon(searchFocused ? Color.cdAccent : Color.cdTextTertiary, size: 16)
            TextField("What do you want to look at all day?", text: typedQuery)
                .accessibilityLabel("Search photos")
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .font(.cd(.title3))
                .foregroundStyle(Color.cdTextPrimary)
                // A height of its own; measured too early, the field cuts off its descenders.
                .frame(height: 22)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 46)
        .background(Color.cdBgPrimary, in: shape)
        .overlay(shape.stroke(searchFocused ? Color.cdAccent : Color.cdBorder, lineWidth: 1))
        .shadow(color: Color.cdAccent.opacity(searchFocused ? 0.25 : 0), radius: 14)
        .animation(.easeOut(duration: 0.2), value: searchFocused)
    }

    private var suggestionRow: some View {
        HStack(spacing: 8) {
            ForEach(Self.suggestions, id: \.self) { word in
                SuggestionChip(word: word, isActive: request.query == word) {
                    request.query = request.query == word ? "" : word
                    request.isTyped = false
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            Text("Photos of at least \(minimumWidth) pixels wide")
            Spacer()
            Text("\(provider.name) gets the words you search for")
        }
        .font(.cd(.callout))
        .foregroundStyle(Color.cdTextTertiary)
        .padding(.horizontal, Self.margin)
        .frame(height: 42)
        .overlay(alignment: .top) { Rectangle().fill(Color.cdBorder).frame(height: 1) }
    }

    // MARK: - Results

    private func results(width: CGFloat, height: CGFloat) -> some View {
        let images = search.images
        let rows = PhotoRows.rows(
            aspects: images.map { PhotoRows.aspect(width: $0.width, height: $0.height) },
            width: width, height: Self.rowHeight, spacing: Self.spacing
        )
        return ScrollView {
            // One stack, because a scroll view leaves out what follows a lazy one.
            VStack(spacing: 0) {
                LazyVStack(alignment: .leading, spacing: Self.spacing) {
                    ForEach(rows) { row in
                        HStack(spacing: Self.spacing) {
                            ForEach(images[row.items]) { image in
                                OnlineImageTile(image: image, reloads: $reloads) { show(image) }
                                    .frame(
                                        width: PhotoRows.aspect(width: image.width, height: image.height) * row.height,
                                        height: row.height
                                    )
                                    .onAppear { search.loadMore(after: image) }
                            }
                        }
                    }
                }
                .padding(.horizontal, Self.margin)

                status(width: width)
                    .padding(.horizontal, Self.margin)
                    .padding(.top, images.isEmpty ? 0 : Self.spacing)
                    .padding(.bottom, PickerScroll.bottomFade)
                    .frame(maxWidth: .infinity, minHeight: images.isEmpty ? height : 0, alignment: images.isEmpty ? .top : .center)
            }
            .padding(.top, PickerScroll.topFade)
            // One set of results dissolves into the next; a further page only adds to it.
            .id(images.first?.id)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.3), value: images.first?.id)
        }
        .scrollPosition($scroll)
        .softScrollEdges()
    }

    /// What stands under the photos, or in their place while there are none.
    @ViewBuilder
    private func status(width: CGFloat) -> some View {
        switch search.phase {
        case .loading where search.images.isEmpty:
            LoadingRows(width: width, height: Self.rowHeight, spacing: Self.spacing)
        case .loading:
            ProgressView()
                .controlSize(.small)
        case .failed(let message):
            VStack(spacing: 14) {
                Text(message)
                    .font(.cd(.title3))
                    .foregroundStyle(Color.cdTextSecondary)
                Button("Try again") { search.retry() }
                    .buttonStyle(CoolDarkButtonStyle(isPrimary: true))
            }
            .padding(.top, 40)
        case .finished where search.images.isEmpty:
            VStack(spacing: 6) {
                Text("No photos this large.")
                    .font(.cd(.title3, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text("Try another word, or the English one.")
                    .font(.cd(.body))
                    .foregroundStyle(Color.cdTextSecondary)
            }
            .padding(.top, 40)
        case .idle, .finished:
            EmptyView()
        }
    }
}

/// Rounded button that searches for the word on it.
private struct SuggestionChip: View {
    let word: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        HoverReader { hovering in
            Button(action: action) {
                Text(word)
                    .font(.cd(.callout, .medium))
                    .foregroundStyle(isActive || hovering ? Color.cdTextPrimary : Color.cdTextSecondary)
                    .lineLimit(1)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(isActive ? Color.cdAccent : hovering ? Color.cdBgHover : Color.cdBgElevated, in: Capsule())
                    .overlay(Capsule().stroke(isActive ? Color.clear : Color.cdHighlightStrokeSoft, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .animation(.easeOut(duration: 0.18), value: hovering)
            .animation(.easeOut(duration: 0.18), value: isActive)
        }
    }
}

/// Pulsing shapes in the layout of the photos that are on their way.
private struct LoadingRows: View {
    let width: CGFloat
    let height: CGFloat
    let spacing: CGFloat

    private static let aspects: [CGFloat] = [1.5, 1.8, 1.5, 2.4, 1.5, 1.5, 1.6, 1.5, 1.9, 1.5, 1.7]

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(PhotoRows.rows(aspects: Self.aspects, width: width, height: height, spacing: spacing).dropLast()) { row in
                HStack(spacing: spacing) {
                    ForEach(row.items, id: \.self) { index in
                        PulsingPlaceholder()
                            .frame(width: Self.aspects[index] * row.height, height: row.height)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Loading photos")
    }
}

/// One search result. It loads its thumbnail when it scrolls into view.
private struct OnlineImageTile: View {
    let image: OnlineImage
    @Binding var reloads: Int
    let onPick: () -> Void

    @State private var thumbnail: CGImage?
    @State private var failed = false

    var body: some View {
        PickerTile(image: thumbnail, title: image.title, detail: image.credit, failed: failed) {
            // A connection that is back serves every tile, so one click reloads them all.
            if failed { reloads += 1 } else { onPick() }
        }
        .task(id: reloads) {
            guard thumbnail == nil else { return }
            failed = false
            let loaded = await OnlineImageLoader.image(image.thumbnailURL)
            guard !Task.isCancelled else { return }
            thumbnail = loaded
            failed = loaded == nil
        }
    }
}
