// SpreadPaper/Views/PhotoSourceButtons.swift

import SwiftUI

/// The two places to get a photo from without a file at hand, as buttons of equal width.
struct PhotoSourceButtons: View {
    let axis: Axis
    var size: CoolDarkButtonStyle.Size = .regular
    let onSearchOnline: () -> Void
    let onUseMacWallpaper: () -> Void

    var body: some View {
        let stack = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: 10))
            : AnyLayout(VStackLayout(spacing: size == .compact ? 6 : 10))
        stack {
            if ImageProviders.areOffered {
                Button(action: onSearchOnline) { label("Find a photo online", glyph: .phosphorMagnifyingGlass) }
            }
            Button(action: onUseMacWallpaper) { label("Use a macOS wallpaper", glyph: .phosphorImageRegular) }
        }
        .buttonStyle(CoolDarkButtonStyle(size: size))
    }

    private func label(_ title: LocalizedStringKey, glyph: ImageResource) -> some View {
        HStack(spacing: 8) {
            Image(glyph: glyph)
                .cdIcon(Color.cdTextSecondary, size: 14)
            Text(title)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
    }
}

/// Accent square with an arrow that marks a place to drop images.
struct DropBadge: View {
    var body: some View {
        Color.cdAccent
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                Image(glyph: .phosphorArrowDownBold)
                    .cdIcon(Color.cdTextPrimary, size: 22)
            }
            .shadow(color: Color.cdAccent.opacity(0.32), radius: 12, y: 4)
    }
}
