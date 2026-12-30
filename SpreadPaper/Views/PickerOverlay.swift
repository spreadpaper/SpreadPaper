// SpreadPaper/Views/PickerOverlay.swift

import SwiftUI

/// Large card over a blurred window, in the style of the creation modal. It takes
/// what room the window has and hands its size to the content.
struct PickerOverlay<Content: View>: View {
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static var cornerRadius: CGFloat { 18 }

    var body: some View {
        ZStack {
            BackdropBlur()
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            Color.cdOverlayScrim
                .ignoresSafeArea()
                .allowsHitTesting(false)

            card
                .frame(maxWidth: 1080, maxHeight: 780)
                .padding(32)
                .opacity(hasAppeared ? 1 : 0)
                .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.97)
                .offset(y: hasAppeared || reduceMotion ? 0 : 12)
        }
        .onAppear {
            withAnimation(.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.38)) { hasAppeared = true }
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: Self.cornerRadius)
        return content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { glow }
            .clipShape(shape)
            .overlay(shape.stroke(Color.cdBorder, lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                CloseButton(action: onClose)
                    .padding(16)
            }
            .shadow(color: .cdShadowStrong, radius: 80, y: 30)
    }

    /// Light falling in from the top, as behind the monitors of the creation modal.
    private var glow: some View {
        Color.cdBgSecondary.overlay {
            RadialGradient(
                colors: [Color.cdAccent.opacity(0.2), .clear],
                center: .top,
                startRadius: 0,
                endRadius: 460
            )
        }
    }
}

extension View {
    /// Fades scrolling content out at the top and bottom instead of cutting it off.
    /// Content needs `PickerScroll.topFade` of space above it to start unfaded.
    func softScrollEdges() -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: PickerScroll.topFade)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: PickerScroll.bottomFade)
            }
        }
    }
}

/// Measurements the scrolling part of every picker shares.
enum PickerScroll {
    static let topFade: CGFloat = 16
    static let bottomFade: CGFloat = 32
}

/// Eyebrow and headline at the top of a picker.
struct PickerHeading: View {
    let eyebrow: LocalizedStringKey
    let title: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow)
                .font(.cd(.subheadline, .semibold))
                .textCase(.uppercase)
                .tracking(1.1)
                .foregroundStyle(Color.cdAccent.opacity(0.9))
            Text(title)
                .font(.cd(.largeTitle, .bold))
                .tracking(-0.48)
                .foregroundStyle(Color.cdTextPrimary)
        }
    }
}

/// Picture button for a picker. The picture fades in once it is there, and under the
/// pointer it grows a little and names itself.
struct PickerTile: View {
    let image: CGImage?
    let title: String
    let detail: String
    /// The picture did not arrive; `onPick` is then the way to ask for it again.
    var failed = false
    let onPick: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HoverReader { hovering in
            Button(action: onPick) {
                picture(hovering: hovering)
            }
            .buttonStyle(PickerTileButtonStyle())
            .scaleEffect(hovering && !reduceMotion ? 1.025 : 1)
            .shadow(color: hovering ? .cdShadowStrong : .clear, radius: 18, y: 10)
            .animation(.spring(duration: 0.32, bounce: 0.25), value: hovering)
            // Lifts the tile over its neighbours while it is larger.
            .zIndex(hovering ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(title), \(detail)"))
        .accessibilityHint(failed ? Text("This photo did not load. Click to try again.") : Text(verbatim: ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onPick() }
    }

    private func picture(hovering: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return ZStack {
            if failed {
                Color.cdBgElevated
                Text("This photo did not load. Click to try again.")
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextSecondary)
                    .multilineTextAlignment(.center)
                    .padding(12)
            } else {
                PulsingPlaceholder()
            }
            if let image {
                // The clear base keeps a filled picture from pushing the tile wider.
                Color.clear.overlay {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 1.06)))
            }
        }
        .overlay(alignment: .bottomLeading) {
            label
                .opacity(hovering && !failed ? 1 : 0)
                .offset(y: hovering || reduceMotion ? 0 : 8)
        }
        .animation(.easeOut(duration: 0.45), value: image != nil)
        .clipShape(shape)
        .overlay(shape.stroke(hovering ? Color.cdAccent : Color.cdHighlightStrokeSoft, lineWidth: hovering ? 2 : 1))
        .contentShape(shape)
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.cd(.callout, .semibold))
                .foregroundStyle(Color.cdTextPrimary)
            Text(verbatim: detail)
                .font(.cd(.subheadline))
                .foregroundStyle(Color.cdTextPrimary.opacity(0.85))
        }
        .lineLimit(1)
        .padding(12)
        .padding(.top, 36)
        .shadow(color: .cdShadowStrong, radius: 3, y: 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Reaches full strength behind the text, so it reads on a bright photo too.
        .background(LinearGradient(
            colors: [.clear, .cdCroppedScrim, .cdCroppedScrim],
            startPoint: .top,
            endPoint: .bottom
        ))
    }
}

/// Gives a little under the click.
private struct PickerTileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Stands where a picture is still loading.
struct PulsingPlaceholder: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Color.cdBgElevated
        } else {
            Color.cdBgElevated
                .phaseAnimator([0.45, 1.0]) { view, opacity in
                    view.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: 0.9)
                }
        }
    }
}
