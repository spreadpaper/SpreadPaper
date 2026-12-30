// SpreadPaper/Services/PhotoRows.swift

import CoreGraphics

/// Lays photos out in rows that fill the width, each photo in its own proportions,
/// so a panorama looks like one before it is opened.
nonisolated struct PhotoRows: Equatable {
    struct Row: Equatable, Identifiable {
        let items: Range<Int>
        let height: CGFloat

        var id: Int { items.lowerBound }
    }

    /// Widest shape a photo is shown in. Anything wider is cropped to it.
    static let widest: CGFloat = 3.2

    static func aspect(width: Int, height: Int) -> CGFloat {
        min(CGFloat(width) / CGFloat(max(height, 1)), widest)
    }

    /// Rows about `height` points tall. The last one keeps that height and may end early.
    static func rows(aspects: [CGFloat], width: CGFloat, height target: CGFloat, spacing: CGFloat) -> [Row] {
        guard width > 0 else { return [] }

        func height(of range: Range<Int>) -> CGFloat {
            (width - spacing * CGFloat(range.count - 1)) / aspects[range].reduce(0, +)
        }

        var rows: [Row] = []
        var start = 0
        var index = 0
        while index < aspects.count {
            let row = start..<(index + 1)
            let full = height(of: row)
            guard full <= target else {
                index += 1
                continue
            }
            // Close the row before or after this photo, whichever comes nearer the height asked for.
            let shorter = start..<index
            if !shorter.isEmpty, height(of: shorter) - target < target - full {
                rows.append(Row(items: shorter, height: height(of: shorter)))
                start = index
            } else {
                rows.append(Row(items: row, height: full))
                index += 1
                start = index
            }
        }
        if start < aspects.count {
            rows.append(Row(items: start..<aspects.count, height: target))
        }
        return rows
    }
}
