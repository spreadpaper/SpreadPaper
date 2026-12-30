import Foundation
import Testing
@testable import SpreadPaper

/// The list of photos that ships with the app.
struct StartingPhotosTests {
    @Test func everyPhotoSuitsAnyDisplayAndNamesItsMaker() {
        let photos = WikimediaCommons.startingPhotos
        #expect(photos.count >= 30)
        #expect(Set(photos.map(\.id)).count == photos.count)
        for photo in photos {
            #expect(photo.width >= ImageSearch.widthRange.upperBound && photo.width > photo.height, "\(photo.title)")
            #expect(!photo.author.isEmpty && !photo.license.isEmpty, "\(photo.title)")
            for url in [photo.pageURL, photo.thumbnailURL, photo.previewURL, photo.fullSizeURL] {
                #expect(url.scheme == "https" && url.host()?.hasSuffix("wikimedia.org") == true, "\(url)")
            }
        }
    }
}
