// SpreadPaper/Services/Analytics.swift

import Foundation
import os

/// Where anonymous usage events go. An empty key turns analytics off, which is how
/// forks and local builds stay silent unless they set their own.
/// The key is a PostHog project API key: it can only send events, never read them,
/// so it is safe in a public repository.
nonisolated enum AnalyticsConfig {
    static let apiKey = "phc_wV23L7Jrh5nEWjVoNA67CJEmTBgA7faiABC2VaZHNSw3"
    /// SpreadPaper's own site, which passes events on to PostHog, so a firewall asks about
    /// a domain the user knows. Installed copies keep calling this address, and the website
    /// repository has a test that keeps it answering.
    static let endpoint = URL(string: "https://spreadpaper.app/ingest/i/v0/e/")!
}

/// The few things SpreadPaper reports. Nothing here names a file, an image, a display
/// or a person: only counts, kinds and versions.
enum AnalyticsEvent: Equatable {
    /// Sent once per launch.
    case appOpened(displayCount: Int)
    /// The first-run wizard handed images to the editor.
    case wizardCompleted(imageCount: Int)
    /// A wallpaper was rendered and set. `succeeded` is false when any display failed.
    case wallpaperApplied(kind: WallpaperType, displayCount: Int, imageCount: Int, succeeded: Bool)

    var name: String {
        switch self {
        case .appOpened: "app_opened"
        case .wizardCompleted: "wizard_completed"
        case .wallpaperApplied: "wallpaper_applied"
        }
    }

    /// Event-specific properties, in plain JSON types.
    var properties: [String: AnalyticsValue] {
        switch self {
        case .appOpened(let displays):
            ["display_count": .int(displays)]
        case .wizardCompleted(let images):
            ["image_count": .int(images)]
        case .wallpaperApplied(let kind, let displays, let images, let succeeded):
            [
                "kind": .string(kind.analyticsName),
                "display_count": .int(displays),
                "image_count": .int(images),
                "succeeded": .bool(succeeded),
            ]
        }
    }
}

/// A JSON scalar, so an event payload stays `Sendable`.
nonisolated enum AnalyticsValue: Equatable, Sendable {
    case string(String)
    case int(Int)
    case bool(Bool)

    var json: Any {
        switch self {
        case .string(let value): value
        case .int(let value): value
        case .bool(let value): value
        }
    }
}

extension WallpaperType {
    /// Stable name sent with events, independent of the label the UI shows.
    var analyticsName: String {
        switch self {
        case .standard: "static"
        case .appearance: "light_dark"
        case .dynamic: "dynamic"
        }
    }
}

/// The app and machine facts every event carries.
struct AnalyticsContext: Equatable {
    var appVersion: String
    var osVersion: String
    var architecture: String

    static var current: AnalyticsContext {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let architecture = "arm64"
        #else
        let architecture = "x86_64"
        #endif
        return AnalyticsContext(
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
            osVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
            architecture: architecture
        )
    }
}

/// Builds the PostHog capture body. Pure, so the exact payload is unit-tested.
enum AnalyticsPayload {
    /// One capture request body for `event`, sent under an anonymous install ID.
    /// `$process_person_profile: false` keeps PostHog from building a person profile,
    /// and `$geoip_disable: true` keeps it from looking up a location from the IP.
    static func body(
        for event: AnalyticsEvent,
        installID: String,
        context: AnalyticsContext,
        apiKey: String,
        timestamp: Date
    ) -> [String: Any] {
        var properties: [String: Any] = [
            "$process_person_profile": false,
            "$geoip_disable": true,
            "$lib": "spreadpaper-macos",
            "$os": "macOS",
            "$os_version": context.osVersion,
            "$app_version": context.appVersion,
            "arch": context.architecture,
        ]
        for (key, value) in event.properties {
            properties[key] = value.json
        }
        return [
            "api_key": apiKey,
            "event": event.name,
            "distinct_id": installID,
            "timestamp": ISO8601DateFormatter().string(from: timestamp),
            "properties": properties,
        ]
    }
}

/// Sends anonymous usage events when the user has not turned them off in Settings.
/// Fire and forget: a failed send is dropped, never retried or stored.
@Observable
final class Analytics {
    static let shared = Analytics()

    private static let installIDKey = "analyticsInstallID"
    private let logger = Logger(subsystem: "com.cattlea.SpreadPaper", category: "Analytics")
    private let settings: AppSettings

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    /// True when events would actually leave the machine.
    var isActive: Bool {
        #if DEBUG
        return false
        #else
        return settings.shareUsageData && !AnalyticsConfig.apiKey.isEmpty
        #endif
    }

    func track(_ event: AnalyticsEvent) {
        guard isActive else { return }
        let body = AnalyticsPayload.body(
            for: event,
            installID: installID(),
            context: .current,
            apiKey: AnalyticsConfig.apiKey,
            timestamp: Date()
        )
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var request = URLRequest(url: AnalyticsConfig.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        let name = event.name
        let logger = logger
        Task.detached(priority: .utility) {
            do {
                _ = try await URLSession.shared.data(for: request)
            } catch {
                logger.info("Analytics event \(name, privacy: .public) not sent: \(error, privacy: .public)")
            }
        }
    }

    /// Forgets the install ID, so turning sharing back on starts as a new, unlinked install.
    func resetInstallID() {
        UserDefaults.standard.removeObject(forKey: Self.installIDKey)
    }

    /// A random ID made on this Mac, with no link to the user or the hardware.
    private func installID() -> String {
        if let existing = UserDefaults.standard.string(forKey: Self.installIDKey) {
            return existing
        }
        let fresh = UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: Self.installIDKey)
        return fresh
    }
}
