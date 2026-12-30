// SpreadPaper/Views/SettingsView.swift

import SwiftUI

/// Native macOS Settings window with a General and an Updates tab.
struct SettingsView: View {
    let manager: WallpaperManager
    @Bindable var navigation: AppNavigation

    var body: some View {
        TabView(selection: $navigation.settingsTab) {
            GeneralSettingsTab(manager: manager)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            UpdatesSettingsTab(canRestart: !navigation.isEditing && !manager.isApplying)
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
                .tag(SettingsTab.updates)
        }
        .frame(width: 480)
    }
}

// MARK: - General

/// Display settings, and the offer to bring in an earlier version's wallpapers.
private struct GeneralSettingsTab: View {
    @State private var settings = AppSettings.shared
    @State private var toastMessage: String? = nil
    @State private var folderPendingRemoval: URL? = nil
    @State private var isImporting: Bool = false
    @State private var canReachEveryDesktop: Bool = SpaceFollower.isAvailable
    let manager: WallpaperManager

    var body: some View {
        Form {
            Section {
                LabeledContent("Default display gap") {
                    HStack(spacing: 6) {
                        TextField("Default display gap", value: gap, format: .number.precision(.fractionLength(0)))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(width: 64)
                        Text("pt")
                            .foregroundStyle(.secondary)
                        Stepper("Default display gap", value: gap, in: 0...1000, step: 1)
                            .labelsHidden()
                    }
                }
            } header: {
                Text("Displays")
            } footer: {
                Text("Gap between adjacent displays in screen points. Per-display widths are set in the editor.")
            }

            Section {
                Toggle("Set the wallpaper on every desktop", isOn: $settings.appliesToEveryDesktop)
                    .disabled(!canReachEveryDesktop)
            } header: {
                Text("Mission Control")
            } footer: {
                Text(canReachEveryDesktop
                    ? "macOS keeps a wallpaper for each desktop. With this on, a wallpaper you apply also goes on your other desktops as you switch to them, replacing the one they had. SpreadPaper stays open until every desktop has it, then quits if its window is closed."
                    : "This version of macOS doesn't tell SpreadPaper which desktops you have. Switch to each one and apply the wallpaper there.")
            }

            Section {
                Toggle("Share anonymous usage data", isOn: $settings.shareUsageData)
            } header: {
                Text("Privacy")
            } footer: {
                Text("Tells us how many people use SpreadPaper and which wallpaper kinds they set, so we know what to fix and build next. Your images and file names never leave your Mac. [What is sent](https://github.com/spreadpaper/SpreadPaper#privacy)")
            }

            if showsLegacySection {
                Section {
                    if manager.canOfferLegacyImport {
                        LabeledContent("Import wallpapers from an earlier version") {
                            if isImporting {
                                ProgressView().controlSize(.small)
                            } else {
                                Button("Import…") { runImport() }
                            }
                        }
                    }
                    if manager.canRemoveLegacyLibrary {
                        LabeledContent("Remove wallpapers from the earlier version") {
                            Button("Remove…", role: .destructive) {
                                folderPendingRemoval = LegacyImportFlow.chooseFolderToRemove(manager: manager)
                            }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: showsLegacySection ? 590 : 500)
        .toast($toastMessage, topPadding: 16)
        .onChange(of: settings.bezelGap) { _, _ in manager.refreshScreens() }
        .onChange(of: settings.appliesToEveryDesktop) { _, isOn in
            if !isOn { manager.spaceFollower.stop() }
        }
        .onChange(of: settings.shareUsageData) { _, isOn in
            if !isOn { Analytics.shared.resetInstallID() }
        }
        .confirmationDialog(
            "Remove the wallpapers saved by earlier versions?",
            isPresented: Binding(
                get: { folderPendingRemoval != nil },
                set: { if !$0 { folderPendingRemoval = nil } }
            ),
            presenting: folderPendingRemoval
        ) { folder in
            Button("Move to Trash", role: .destructive) { removeLibrary(at: folder) }
            Button("Cancel", role: .cancel) { folderPendingRemoval = nil }
        } message: { _ in
            Text("They'll be moved to the Trash. Wallpapers you've already imported stay in SpreadPaper.")
        }
    }

    /// True while there is either something to bring in or something to clear away.
    private var showsLegacySection: Bool {
        manager.canOfferLegacyImport || manager.canRemoveLegacyLibrary
    }

    /// Brings in an earlier version's wallpapers and confirms what arrived.
    private func runImport() {
        guard let url = LegacyImportFlow.chooseFolderToImport(manager: manager) else { return }
        isImporting = true
        Task {
            let count = await manager.importLegacyLibrary(from: url)
            isImporting = false
            if let count {
                toastMessage = LegacyImportFlow.importedMessage(count: count)
            }
        }
    }

    /// Sends the chosen folder to the Trash and confirms that it went.
    private func removeLibrary(at folder: URL) {
        Task {
            if await manager.removeLegacyLibrary(at: folder) {
                toastMessage = "Moved to the Trash."
            }
            folderPendingRemoval = nil
        }
    }

    /// Binding that keeps typed values inside the stepper range.
    private var gap: Binding<Double> {
        Binding(
            get: { settings.bezelGap },
            set: { settings.bezelGap = min(max($0, 0), 1000) }
        )
    }
}

// MARK: - Updates

/// Update status, the steps to a new version and release note links.
private struct UpdatesSettingsTab: View {
    @State private var updateChecker = UpdateChecker.shared
    @State private var isLoadingChangelog = false
    @State private var isFromHomebrew = InstalledUpdate.isFromHomebrew(running: UpdateChecker.shared.currentVersion)
    @State private var hasCopiedCommand = false
    let canRestart: Bool

    private static let unsavedMessage = String(localized: "Save the wallpaper you're working on and go back to the gallery first, or you lose your changes.")
    private static let homebrewCommand = "brew update && brew upgrade --cask spreadpaper/tap/spreadpaper"

    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    private let maxReleaseNotes = 6

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: version)
                LabeledContent("Status", value: statusText)
                LabeledContent("Last checked", value: lastCheckedText)
                HStack {
                    Spacer()
                    if updateChecker.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button("Check for Updates") {
                        Task { await updateChecker.checkForUpdates() }
                    }
                    .disabled(updateChecker.isChecking)
                }
            } footer: {
                if let error = updateChecker.error {
                    Text(error)
                        .foregroundStyle(.red)
                }
            }

            if let notice = updateChecker.restartNotice {
                restartSection(notice)
            } else if let version = updateChecker.availableVersion {
                if isFromHomebrew {
                    homebrewSection(version: version)
                } else {
                    downloadSection(version: version)
                }
            }

            Section("Release notes") {
                if updateChecker.changelog.isEmpty {
                    Text(isLoadingChangelog ? "Loading…" : "No release notes available.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(updateChecker.changelog.prefix(maxReleaseNotes), id: \.version) { entry in
                        releaseLink(for: entry)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(height: hasUpdateSection ? 640 : 520)
        .task {
            if updateChecker.updateInfo == nil && !updateChecker.isChecking {
                await updateChecker.checkForUpdates()
            }
            if updateChecker.changelog.isEmpty {
                isLoadingChangelog = true
                await updateChecker.fetchChangelog()
                isLoadingChangelog = false
            }
        }
    }

    private var hasUpdateSection: Bool {
        updateChecker.waitingCopy != nil || updateChecker.availableVersion != nil
    }

    /// Finishes an update whose files are already in place.
    private func restartSection(_ notice: UpdateNotice) -> some View {
        Section {
            LabeledContent(notice.title) {
                Button(notice.actionTitle) {
                    if updateChecker.isRestartBlocked {
                        updateChecker.allowBlockedVersion()
                    } else {
                        Task { await updateChecker.restart() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canRestart || updateChecker.isRestarting)
            }
        } footer: {
            Text(canRestart ? notice.message : Self.unsavedMessage)
        }
    }

    /// The way to a new version for everyone who downloaded the app.
    private func downloadSection(version: String) -> some View {
        Section {
            LabeledContent("1. Download the new version") {
                Button("Download and Quit") {
                    if updateChecker.downloadDMG() { NSApp.terminate(nil) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canRestart)
            }
            Text("2. Open the download, drag SpreadPaper onto Applications and choose Replace.")
            Text("3. Open SpreadPaper from Applications. macOS blocks each new version once: click Done, then Open Anyway at the bottom of System Settings > Privacy & Security.")
        } header: {
            Text("Update to \(version)")
        } footer: {
            Text(canRestart ? String(localized: "SpreadPaper quits because macOS can't replace an app that is open. Your wallpaper stays on your displays.") : Self.unsavedMessage)
        }
    }

    /// The way to a new version for Homebrew users, whose copy Homebrew keeps track of.
    private func homebrewSection(version: String) -> some View {
        Section("Update to \(version)") {
            LabeledContent("1. Run this in Terminal") {
                Button(hasCopiedCommand ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Self.homebrewCommand, forType: .string)
                    hasCopiedCommand = true
                }
                .buttonStyle(.borderedProminent)
            }
            Text(Self.homebrewCommand)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
            Text("2. Come back here and click Restart Now.")
        }
    }

    /// Update state as a short label for the Status row.
    private var statusText: String {
        if let waiting = updateChecker.waitingCopy { return "Restart to use v\(waiting.version)" }
        guard let info = updateChecker.updateInfo else { return "Not checked" }
        return info.isUpdateAvailable ? "Update available (v\(info.latestVersion))" : "Up to date"
    }

    private var lastCheckedText: String {
        guard let date = updateChecker.lastCheckDate else { return "Never" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Row linking one changelog entry to its GitHub release page.
    @ViewBuilder
    private func releaseLink(for entry: ChangelogEntry) -> some View {
        Link(destination: entry.releaseURL) {
            HStack {
                Text("v\(entry.version)")
                Spacer()
                if let date = entry.date {
                    Text(date)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
    }
}
