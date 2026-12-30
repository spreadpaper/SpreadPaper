import CoreGraphics
import Testing
@testable import SpreadPaper

/// Rows of photos and the miniature of the displays in the online picker.
struct PhotoLayoutTests {
    @Test func everyFullRowFillsTheWidthAndEveryPhotoAppearsOnce() {
        let aspects: [CGFloat] = [1.5, 1.5, 3.2, 1.3, 1.8, 1.5, 1.5, 2.5, 1.5, 1.4, 1.5]
        let rows = PhotoRows.rows(aspects: aspects, width: 900, height: 190, spacing: 14)
        for row in rows.dropLast() {
            let width = aspects[row.items].reduce(0) { $0 + $1 * row.height } + 14 * CGFloat(row.items.count - 1)
            #expect(abs(width - 900) < 0.01)
            #expect(row.height > 120 && row.height < 300)
        }
        #expect(rows.flatMap { Array($0.items) } == Array(aspects.indices))
    }

    @Test func aShortLastRowIsNotBlownUp() {
        let rows = PhotoRows.rows(aspects: [1.5], width: 900, height: 190, spacing: 14)
        #expect(rows == [PhotoRows.Row(items: 0..<1, height: 190)])
    }

    @Test func aPanoramaIsCappedAndNoWidthGivesNoRows() {
        #expect(PhotoRows.aspect(width: 34_033, height: 5265) == PhotoRows.widest)
        #expect(PhotoRows.rows(aspects: [1.5], width: 0, height: 190, spacing: 14).isEmpty)
    }

    @Test func theMiniatureKeepsTheArrangementTopToBottom() {
        let upper = CGRect(x: 0, y: 1000, width: 1000, height: 1000)
        let lower = CGRect(x: 0, y: 0, width: 1000, height: 1000)
        let layout = DisplayMiniature(displays: [lower, upper], fitting: CGSize(width: 500, height: 200))
        #expect(layout.size == CGSize(width: 100, height: 200))
        #expect(layout.panels[1].minY < layout.panels[0].minY)
        #expect(layout.panels[0] == CGRect(x: 2, y: 102, width: 96, height: 96))
    }

    @Test func noDisplaysStillGivesAPreview() {
        #expect(DisplayMiniature(displays: [], fitting: CGSize(width: 160, height: 160)).panels.count == 1)
    }
}
