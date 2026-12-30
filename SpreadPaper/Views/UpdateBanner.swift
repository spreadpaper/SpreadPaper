// SpreadPaper/Views/UpdateBanner.swift

import SwiftUI

/// What the gallery has to say about updates, most pressing first.
enum UpdateNotice: Equatable {
    /// macOS refused to open the new copy.
    case blocked(version: String)
    /// A newer copy is in place and this process is the old one.
    case restart(version: String)
    /// This launch is the first one after an update.
    case completed(version: String)
    /// A newer release is out.
    case available(version: String)

    /// How long "Later" keeps the banner away. The sidebar button stays.
    static let snooze: TimeInterval = 3 * 24 * 60 * 60

    /// Picks the one notice to show.
    ///
    /// - Parameters:
    ///   - waiting: Version on disk that a restart would open.
    ///   - isBlocked: Whether macOS refused that version.
    ///   - completed: Version this launch updated to.
    ///   - available: Newer release that can be downloaded.
    ///   - snoozed: Version the user put off, and when.
    ///   - now: Current time.
    static func current(
        waiting: String?,
        isBlocked: Bool,
        completed: String?,
        available: String?,
        snoozed: (version: String, date: Date)?,
        now: Date
    ) -> UpdateNotice? {
        if let waiting { return isBlocked ? .blocked(version: waiting) : .restart(version: waiting) }
        if let completed { return .completed(version: completed) }
        guard let available else { return nil }
        if let snoozed, snoozed.version == available, now.timeIntervalSince(snoozed.date) < snooze { return nil }
        return .available(version: available)
    }

    var title: String {
        switch self {
        case .blocked(let version): String(localized: "macOS blocked SpreadPaper \(version)")
        case .restart(let version): String(localized: "SpreadPaper \(version) is installed")
        case .completed(let version): String(localized: "SpreadPaper is updated to version \(version)")
        case .available(let version): String(localized: "SpreadPaper \(version) is out")
        }
    }

    var message: String {
        switch self {
        case .blocked:
            String(localized: "It does this for apps without a paid Apple certificate. SpreadPaper quits, and in Privacy & Security you scroll down and click Open Anyway to start the new version.")
        case .restart:
            String(localized: "You're still using the old version. Restart to switch to the new one.")
        case .completed:
            String(localized: "Your wallpapers and settings are all still here.")
        case .available:
            String(localized: "Updating takes a minute, and your wallpapers and settings stay.")
        }
    }

    var actionTitle: String {
        switch self {
        case .blocked: String(localized: "Quit and Open Settings")
        case .restart: String(localized: "Restart Now")
        case .completed: String(localized: "See What's New")
        case .available: String(localized: "Update…")
        }
    }

    /// Label of the button that puts the banner away; nil where only the action helps.
    var dismissTitle: String? {
        switch self {
        case .blocked, .restart: nil
        case .completed: String(localized: "Done")
        case .available: String(localized: "Later")
        }
    }

    var systemImage: String {
        switch self {
        case .blocked: "hand.raised.fill"
        case .restart: "arrow.clockwise.circle.fill"
        case .completed: "checkmark.circle.fill"
        case .available: "arrow.down.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .blocked: .cdDynamicTint
        case .restart, .available: .cdAccent
        case .completed: .cdSuccess
        }
    }
}

/// Gallery banner for one `UpdateNotice`.
struct UpdateBanner: View {
    let notice: UpdateNotice
    let isActionDisabled: Bool
    let onAction: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: notice.systemImage)
                .font(.cd(.title3, .semibold))
                .foregroundStyle(notice.tint)

            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title)
                    .font(.cd(.callout, .semibold))
                    .foregroundStyle(Color.cdTextPrimary)
                Text(notice.message)
                    .font(.cd(.callout))
                    .foregroundStyle(Color.cdTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                if let dismissTitle = notice.dismissTitle {
                    Button(dismissTitle, action: onDismiss)
                        .buttonStyle(CoolDarkButtonStyle(size: .compact))
                }
                Button(notice.actionTitle, action: onAction)
                    .buttonStyle(CoolDarkButtonStyle(isPrimary: true, size: .compact))
                    .disabled(isActionDisabled)
            }
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(notice.tint.opacity(0.12))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.cdBorder).frame(height: 1)
        }
    }
}
