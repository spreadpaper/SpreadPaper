// SpreadPaper/Views/SpaceRunBanner.swift

import SwiftUI

/// Gallery banner shown while other desktops still wait for the applied wallpaper.
/// Goes away by itself once each of them has it.
struct SpaceRunBanner: View {
    let run: SpaceRun
    let onStop: () -> Void

    /// How far along it is, counted in desktops.
    static func title(for run: SpaceRun) -> String {
        "Wallpaper set on \(run.done.count) of \(run.total) desktops"
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "rectangle.on.rectangle")
                .font(.cd(.body, .semibold))
                .foregroundStyle(Color.cdAccent)

            VStack(alignment: .leading, spacing: 3) {
                Text(Self.title(for: run))
                    .font(.cd(.callout, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text("Switch to each of the others to set it there too, or stop to leave them as they are. You can close this window.")
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Button("Stop", action: onStop)
                .buttonStyle(CoolDarkButtonStyle(size: .compact))
                .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.cdBgSecondary)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.cdBorder).frame(height: 1)
        }
    }
}
