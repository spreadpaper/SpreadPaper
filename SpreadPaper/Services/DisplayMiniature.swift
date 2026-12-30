// SpreadPaper/Services/DisplayMiniature.swift

import CoreGraphics

/// The user's display arrangement scaled down to fit a preview, y pointing down.
nonisolated struct DisplayMiniature: Equatable {
    let size: CGSize
    let panels: [CGRect]

    /// Space cut from each panel edge, so neighbours read as separate displays.
    private static let inset: CGFloat = 2

    /// Without any display it shows a single 16:10 one.
    init(displays: [CGRect], fitting available: CGSize) {
        let frames = displays.isEmpty ? [CGRect(x: 0, y: 0, width: 1600, height: 1000)] : displays
        let bounds = frames.reduce(CGRect.null) { $0.union($1) }
        let scale = max(0, min(available.width / bounds.width, available.height / bounds.height))
        size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        panels = frames.map { frame in
            let scaled = CGRect(
                x: (frame.minX - bounds.minX) * scale,
                y: (bounds.maxY - frame.maxY) * scale,
                width: frame.width * scale,
                height: frame.height * scale
            )
            return scaled.width > Self.inset * 2 && scaled.height > Self.inset * 2
                ? scaled.insetBy(dx: Self.inset, dy: Self.inset) : scaled
        }
    }
}
