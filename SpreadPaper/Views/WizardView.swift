// SpreadPaper/Views/WizardView.swift

import SwiftUI
import UniformTypeIdentifiers

/// Two-step first-launch flow: display count, then image selection that opens the editor.
/// Either step can be skipped, which opens the gallery instead.
struct WizardView: View {
    @Bindable var navigation: AppNavigation
    @State private var settings = AppSettings.shared
    @State private var step = 1
    @State private var displayCount = NSScreen.screens.count
    @State private var isDropTargeted = false
    @State private var showingOnlinePicker = false
    @State private var showingMacWallpapers = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Width the drop zone and the buttons under it share.
    private static let dropZoneWidth: CGFloat = 440

    var body: some View {
        VStack(spacing: 0) {
            // Step indicators
            HStack(spacing: 6) {
                ForEach(1...2, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i <= step ? Color.cdAccent : Color.cdBorder)
                        .frame(width: 24, height: 4)
                }
            }
            .padding(.top, 24)

            Spacer()

            if step == 1 {
                welcomeStep
                    .transition(stepTransition(towards: -28))
            } else {
                pickImageStep
                    .transition(stepTransition(towards: 28))
            }

            Spacer()

            // Navigation buttons
            HStack {
                if step > 1 {
                    Button(action: { withAnimation { step -= 1 } }) {
                        Text("← Back")
                            .font(.cd(.subheadline))
                            .foregroundStyle(Color.cdTextSecondary)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button(action: skip) {
                    Text("Skip for now")
                        .font(.cd(.subheadline))
                        .foregroundStyle(Color.cdTextSecondary)
                        .padding(10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(-10)
                .help("Start without a wallpaper. You can create one whenever you like.")

                if step == 1 {
                    Button("Continue") {
                        withAnimation { step = 2 }
                    }
                    .buttonStyle(CoolDarkButtonStyle(isPrimary: true))
                    .padding(.leading, 12)
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.cdBgPrimary)
        .overlay {
            if showingOnlinePicker {
                OnlineImagePicker(
                    displays: NSScreen.screens.map(\.frame),
                    onCancel: { showingOnlinePicker = false },
                    onPick: { openEditor(with: [$0]) }
                )
                .transition(.opacity)
            }
            if showingMacWallpapers {
                MacWallpaperPicker(
                    onCancel: { showingMacWallpapers = false },
                    onPick: { openEditor(with: [$0]) }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: showingOnlinePicker)
        .animation(.easeInOut(duration: 0.18), value: showingMacWallpapers)
    }

    /// Slides a step to and from its own side. The old one is gone before the
    /// new one shows, so their texts never run through each other.
    private func stepTransition(towards x: CGFloat) -> AnyTransition {
        let slide = AnyTransition.opacity.combined(with: .offset(x: reduceMotion ? 0 : x))
        return .asymmetric(
            insertion: slide.animation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.42).delay(0.12)),
            removal: slide.animation(.easeIn(duration: 0.12))
        )
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            MonitorPairIllustration()

            Text("Welcome to SpreadPaper")
                .font(.cd(.largeTitle, .bold))
                .foregroundStyle(Color.cdTextPrimary)

            Text("One wallpaper across all your monitors.\nPick an image and position it.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Text(DisplayInfo.countLabel(displayCount))
                .font(.cd(.callout, .semibold))
                .foregroundStyle(Color.cdAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)
                .background(Color.cdBgElevated)
                .clipShape(Capsule())
        }
    }

    private var pickImageStep: some View {
        VStack(spacing: 14) {
            Text("Choose your wallpaper images")
                .font(.cd(.title, .bold))
                .foregroundStyle(Color.cdTextPrimary)

            Text("Two or more make a dynamic wallpaper.")
                .font(.cd(.body))
                .foregroundStyle(Color.cdTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            // Drop zone
            Button(action: pickImage) {
                VStack(spacing: 10) {
                    DropBadge()

                    Text("Drop images here")
                        .font(.cd(.body))
                        .foregroundStyle(Color.cdTextSecondary)

                    Text("or browse files")
                        .font(.cd(.callout))
                        .foregroundStyle(Color.cdAccent)
                }
                .frame(width: Self.dropZoneWidth)
                .padding(.vertical, 36)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 4]))
                        .foregroundStyle(isDropTargeted ? Color.cdAccent : Color.cdBorder)
                )
                .background(Color.cdBgElevated.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .animation(.easeInOut(duration: 0.15), value: isDropTargeted)
            .dropDestination(for: URL.self) { urls, _ in
                acceptDrop(urls)
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }

            PhotoSourceButtons(
                axis: .horizontal,
                onSearchOnline: { showingOnlinePicker = true },
                onUseMacWallpaper: { showingMacWallpapers = true }
            )
            .frame(width: Self.dropZoneWidth)

            FindWallpaperLink()
        }
    }

    /// Opens a multi-select image panel and hands the chosen files to the editor.
    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = "Select one or more images"
        guard panel.runModal() == .OK else { return }
        openEditor(with: panel.urls)
    }

    /// Opens the editor with the dropped images; refuses drops that carry none.
    private func acceptDrop(_ urls: [URL]) -> Bool {
        let images = ImageFileFilter.imageURLs(from: urls)
        guard !images.isEmpty else { return false }
        openEditor(with: images)
        return true
    }

    /// Leaves the wizard for the gallery, for good. Not reported as a finished
    /// wizard, since no image was picked.
    private func skip() {
        settings.hasCompletedWizard = true
        navigation.navigateToGallery()
    }

    /// Finishes the wizard and hands the images to a new editor.
    /// One image means static, two or more mean dynamic.
    private func openEditor(with urls: [URL]) {
        guard !urls.isEmpty else { return }
        settings.hasCompletedWizard = true
        Analytics.shared.track(.wizardCompleted(imageCount: urls.count))
        let type: WallpaperType = urls.count == 1 ? .standard : .dynamic
        navigation.navigateToNewEditor(type: type, imageURLs: urls)
    }
}

/// Two monitors side by side showing one photograph spread across both.
/// The scene runs on behind the gap, as the app spreads a wallpaper.
private struct MonitorPairIllustration: View {
    /// Size of one monitor panel.
    private let panel = CGSize(width: 80, height: 52)

    /// Space between the two panels, which the scene runs on behind.
    private let gap: CGFloat = 3

    /// Size of the scene both panels are cut from.
    private var spread: CGSize {
        CGSize(width: panel.width * 2 + gap, height: panel.height)
    }

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<2, id: \.self) { index in
                SpreadPhoto(
                    slice: PanelSlice(
                        spread: spread,
                        frame: CGRect(
                            x: (panel.width + gap) * CGFloat(index),
                            y: 0,
                            width: panel.width,
                            height: panel.height
                        )
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.cdHighlightStroke, lineWidth: 1)
                )
                .shadow(color: .cdShadowStrong, radius: 10, y: 4)
            }
        }
    }
}
