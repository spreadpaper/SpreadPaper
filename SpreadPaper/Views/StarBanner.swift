// SpreadPaper/Views/StarBanner.swift

import SwiftUI

/// Gallery banner asking for a GitHub star once the app has proved itself.
/// Either button puts it away for good.
struct StarBanner: View {
    let onStar: () -> Void
    let onDecline: () -> Void

    /// Wallpapers set on every display before the ask. Most people set one or two
    /// in their first session and quit, so a higher bar would rarely be reached.
    static let appliesBeforeAsking = 2

    static let repositoryURL = URL(string: "https://github.com/spreadpaper/SpreadPaper")!

    /// True once enough wallpapers went up and the user has not answered yet.
    static func isDue(applies: Int, isAnswered: Bool) -> Bool {
        !isAnswered && applies >= appliesBeforeAsking
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "star.fill")
                .font(.cd(.body, .semibold))
                .foregroundStyle(Color.cdAccent)

            VStack(alignment: .leading, spacing: 3) {
                Text("SpreadPaper is free and open source")
                    .font(.cd(.callout, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text("If you have a GitHub account, your star helps other people with several monitors find it.")
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button("No thanks", action: onDecline)
                    .buttonStyle(CoolDarkButtonStyle(size: .compact))
                Button("Star on GitHub", action: onStar)
                    .buttonStyle(CoolDarkButtonStyle(isPrimary: true, size: .compact))
            }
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
