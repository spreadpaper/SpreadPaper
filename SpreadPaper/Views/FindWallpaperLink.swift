// SpreadPaper/Views/FindWallpaperLink.swift

import SwiftUI

/// Link shown where the app asks for an image, for people who want to look for one themselves.
/// It opens the wallpaper size calculator on the website, which works out how many
/// pixels a set of displays needs and searches for wallpapers of that size.
struct FindWallpaperLink: View {
    /// Tagged so the website can tell visits from the app apart.
    static let destination = URL(
        string: "https://spreadpaper.app/wallpaper-size-calculator/?utm_source=app&utm_medium=referral&utm_campaign=find-wallpaper"
    )!

    var body: some View {
        Link("See what image size your displays need", destination: Self.destination)
            .font(.cd(.callout))
            .foregroundStyle(Color.cdAccent)
            .pointerStyle(.link)
    }
}
