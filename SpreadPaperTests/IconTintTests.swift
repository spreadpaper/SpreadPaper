import AppKit
import SwiftUI
import Testing
@testable import SpreadPaper

/// Issue #116: every glyph is tinted by `Image.cdIcon(_:size:)`.
@MainActor
struct IconTintTests {
    /// sRGB components of a theme token.
    private static func components(_ color: Color) -> (r: Double, g: Double, b: Double) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .black
        return (c.redComponent, c.greenComponent, c.blueComponent)
    }

    /// Pixels of a rendered view whose colour is nearer the tint than the ground.
    private static func tintedPixels<V: View>(_ view: V, tint: Color, ground: Color) -> Int {
        let host = NSHostingView(rootView: AnyView(
            ZStack { ground; view }.frame(width: 64, height: 64)
        ))
        host.frame = NSRect(x: 0, y: 0, width: 64, height: 64)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            Issue.record("the test host gave no bitmap to read back")
            return 0
        }
        host.cacheDisplay(in: host.bounds, to: rep)

        let t = components(tint)
        let g = components(ground)
        var hits = 0
        for x in 0..<rep.pixelsWide {
            for y in 0..<rep.pixelsHigh {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let toTint = abs(c.redComponent - t.r) + abs(c.greenComponent - t.g) + abs(c.blueComponent - t.b)
                let toGround = abs(c.redComponent - g.r) + abs(c.greenComponent - g.g) + abs(c.blueComponent - g.b)
                if toTint < toGround { hits += 1 }
            }
        }
        return hits
    }

    @Test func everyGlyphDrawsInkInTheTintColour() {
        let glyphs: [ImageResource] = [
            .phosphorArrowDownBold, .phosphorArrowsLeftRight, .phosphorArrowsOutSimple,
            .phosphorCaretDown, .phosphorCaretLeft, .phosphorEye, .phosphorFileArrowDown,
            .phosphorGear, .phosphorImageRegular, .phosphorMagnifyingGlass, .phosphorMinus,
            .phosphorPlus, .phosphorPlusBold,
        ]
        for glyph in glyphs {
            let hits = Self.tintedPixels(
                Image(glyph: glyph).cdIcon(Color.cdTextTertiary, size: 40),
                tint: .cdTextTertiary,
                ground: .cdBgElevated
            )
            // A minus is the least ink: a 28 by 2.5 point bar.
            #expect(hits > 40, "\(glyph) drew \(hits) pixels in its tint")
        }
    }

    @Test func anUntintedGroundDrawsNoInk() {
        let hits = Self.tintedPixels(
            Color.clear.frame(width: 40, height: 40),
            tint: .cdTextTertiary,
            ground: .cdBgElevated
        )
        #expect(hits == 0, "the control rendered \(hits) tinted pixels with no glyph")
    }
}
