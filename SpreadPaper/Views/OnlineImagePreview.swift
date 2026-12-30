// SpreadPaper/Views/OnlineImagePreview.swift

import SwiftUI

/// One photo spread over the user's displays, with its maker and the button that takes it.
struct OnlineImagePreview: View {
    let image: OnlineImage
    let displays: [CGRect]
    let hasPrevious: Bool
    let hasNext: Bool
    /// Moves to the next result, or to the one before with a negative step.
    let onStep: (Int) -> Void
    let onBack: () -> Void
    let onPick: (URL) -> Void

    @State private var picture: CGImage?
    @State private var download: Task<Void, Never>?
    @State private var downloadFailed = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                stepButton(-1, label: "Previous photo", shortcut: .leftArrow)
                    .disabled(!hasPrevious)
                    .opacity(hasPrevious ? 1 : 0.35)
                DisplaySpread(picture: picture, displays: displays)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                stepButton(1, label: "Next photo", shortcut: .rightArrow)
                    .disabled(!hasNext)
                    .opacity(hasNext ? 1 : 0.35)
            }
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 32)

            details
        }
        .background { glow }
        .task(id: image) {
            download?.cancel()
            download = nil
            downloadFailed = false
            // The thumbnail is already here, so it bridges the wait for the larger one.
            if let small = await OnlineImageLoader.image(image.thumbnailURL), !Task.isCancelled {
                show(small)
            }
            if let large = await OnlineImageLoader.image(image.previewURL), !Task.isCancelled {
                show(large)
            }
        }
        .onDisappear { download?.cancel() }
    }

    private func show(_ picture: CGImage) {
        withAnimation(.easeOut(duration: 0.35)) { self.picture = picture }
    }

    /// The photo's own colours, blurred over the whole card.
    private var glow: some View {
        ZStack {
            Color.cdCanvasBg
            if let picture {
                Color.clear.overlay {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                .clipped()
                .blur(radius: 70, opaque: true)
                .opacity(0.4)
            }
        }
    }

    private func stepButton(_ step: Int, label: LocalizedStringKey, shortcut: KeyEquivalent) -> some View {
        HoverReader { hovering in
            Button { onStep(step) } label: {
                Image(glyph: .phosphorCaretLeft)
                    .cdIcon(hovering ? Color.cdTextPrimary : Color.cdTextSecondary, size: 16)
                    .scaleEffect(x: step < 0 ? 1 : -1)
                    .frame(width: 40, height: 40)
                    .background(hovering ? Color.cdActiveFill : Color.cdHoverFill, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .keyboardShortcut(shortcut, modifiers: [])
            .animation(.easeOut(duration: 0.18), value: hovering)
        }
    }

    // MARK: - Details

    private var details: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: image.title)
                    .font(.cd(.title2, .bold))
                    .foregroundStyle(Color.cdTextPrimary)
                    .lineLimit(1)
                if downloadFailed {
                    Text("The photo couldn't be downloaded. Try again, or pick another one.")
                        .foregroundStyle(Color.cdDanger)
                } else {
                    HStack(spacing: 6) {
                        // The limit has to sit on the text; a link ignores it.
                        Link(destination: image.authorURL ?? image.pageURL) {
                            Text("Photo by \(image.author)").underline().lineLimit(1)
                        }
                        Link(destination: image.pageURL) {
                            Text("on \(image.source)").underline().fixedSize()
                        }
                        Text(verbatim: "· \(image.width)×\(image.height)")
                            .monospacedDigit()
                            .fixedSize()
                    }
                    .tint(Color.cdTextSecondary)
                    .pointerStyle(.link)
                    .foregroundStyle(Color.cdTextSecondary)
                }
            }
            .font(.cd(.body))
            // Two titles fading through each other are unreadable, so the text just switches.
            .contentTransition(.identity)

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                Button("Back to photos", action: onBack)
                    .buttonStyle(CoolDarkButtonStyle())
                Button(action: take) {
                    HStack(spacing: 8) {
                        if download != nil {
                            ProgressView().controlSize(.small).tint(Color.cdTextPrimary)
                        }
                        Text(download == nil ? "Use this photo" : "Downloading…")
                    }
                }
                .buttonStyle(CoolDarkButtonStyle(isPrimary: true))
                .keyboardShortcut(.defaultAction)
                .disabled(download != nil)
            }
            .fixedSize()
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .background(Color.cdBgPrimary.opacity(0.55))
        .overlay(alignment: .top) { Rectangle().fill(Color.cdHighlightStrokeSoft).frame(height: 1) }
    }

    /// Downloads the original, then hands over the file. Leaving the photo stops it.
    private func take() {
        guard download == nil else { return }
        downloadFailed = false
        download = Task {
            let file = try? await OnlineImageLoader.download(image)
            guard !Task.isCancelled else { return }
            download = nil
            if let file {
                onPick(file)
            } else {
                downloadFailed = true
            }
        }
    }
}

/// The photo behind the user's displays, in their real arrangement, showing only through them.
private struct DisplaySpread: View {
    let picture: CGImage?
    let displays: [CGRect]

    var body: some View {
        GeometryReader { geo in
            let layout = DisplayMiniature(displays: displays, fitting: geo.size)
            ZStack(alignment: .topLeading) {
                PulsingPlaceholder()
                if let picture {
                    Color.clear.overlay {
                        Image(decorative: picture, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .id(ObjectIdentifier(picture))
                    .transition(.opacity)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .mask(alignment: .topLeading) { panels(layout) { $0.fill(.white) } }
            .overlay(alignment: .topLeading) { panels(layout) { $0.strokeBorder(Color.cdHighlightStroke, lineWidth: 1) } }
            .compositingGroup()
            .shadow(color: .cdShadowStrong, radius: 30, y: 16)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .accessibilityElement()
        .accessibilityLabel("The photo across your displays")
    }

    private func panels(_ layout: DisplayMiniature, draw: @escaping (RoundedRectangle) -> some View) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(layout.panels.enumerated()), id: \.offset) { _, panel in
                draw(RoundedRectangle(cornerRadius: 7))
                    .frame(width: panel.width, height: panel.height)
                    .offset(x: panel.minX, y: panel.minY)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }
}
