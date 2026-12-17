import Foundation
import Testing
@testable import SpreadPaper

/// Usage events carry counts, kinds and versions, and nothing that identifies a person.
@MainActor
struct AnalyticsPayloadTests {
    private let context = AnalyticsContext(appVersion: "1.11.0", osVersion: "15.2.0", architecture: "arm64")

    private func body(_ event: AnalyticsEvent) -> [String: Any] {
        AnalyticsPayload.body(
            for: event,
            installID: "install-id",
            context: context,
            apiKey: "phc_test",
            timestamp: Date(timeIntervalSince1970: 0)
        )
    }

    private func properties(_ event: AnalyticsEvent) throws -> [String: Any] {
        try #require(body(event)["properties"] as? [String: Any])
    }

    @Test func everyEventSkipsPersonProfilesAndGeoIP() throws {
        let events: [AnalyticsEvent] = [
            .appOpened(displayCount: 2),
            .wizardCompleted(imageCount: 1),
            .wallpaperApplied(kind: .dynamic, displayCount: 3, imageCount: 8, succeeded: true),
        ]
        for event in events {
            let props = try properties(event)
            #expect(props["$process_person_profile"] as? Bool == false, "\(event.name) builds a person profile")
            #expect(props["$geoip_disable"] as? Bool == true, "\(event.name) allows a GeoIP lookup")
        }
    }

    @Test func envelopeCarriesKeyEventAndAnonymousID() {
        let envelope = body(.appOpened(displayCount: 1))
        #expect(envelope["api_key"] as? String == "phc_test")
        #expect(envelope["event"] as? String == "app_opened")
        #expect(envelope["distinct_id"] as? String == "install-id")
        #expect(envelope["timestamp"] as? String == "1970-01-01T00:00:00Z")
        #expect(Set(envelope.keys) == ["api_key", "event", "distinct_id", "timestamp", "properties"])
    }

    @Test func applyReportsOnlyKindAndCounts() throws {
        let props = try properties(.wallpaperApplied(kind: .appearance, displayCount: 2, imageCount: 2, succeeded: false))
        #expect(props["kind"] as? String == "light_dark")
        #expect(props["display_count"] as? Int == 2)
        #expect(props["image_count"] as? Int == 2)
        #expect(props["succeeded"] as? Bool == false)
        let expected: Set<String> = [
            "$process_person_profile", "$geoip_disable", "$lib", "$os", "$os_version", "$app_version", "arch",
            "kind", "display_count", "image_count", "succeeded",
        ]
        #expect(Set(props.keys) == expected)
    }

    @Test func kindNamesStayStableWhateverTheUILabelSays() {
        #expect(WallpaperType.standard.analyticsName == "static")
        #expect(WallpaperType.appearance.analyticsName == "light_dark")
        #expect(WallpaperType.dynamic.analyticsName == "dynamic")
    }
}
