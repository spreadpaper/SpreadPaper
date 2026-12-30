// SpreadPaper/Views/SettingsView.swift

import SwiftUI

/// Native macOS Settings window with a General and an Updates tab.
struct SettingsView: View {
    let manager: WallpaperManager

    var body: some View {
        TabView {
            GeneralSettingsTab(manager: manager)
                .tabItem { Label("General", systemImage: "gearshape") }
            UpdatesSettingsTab()
                .tabItem { Label("Updates", systemImage: "arrow.triangle.2.circlepath") }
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
                                manager.lastError = nil
                                folderPendingRemoval = LegacyImportFlow.chooseFolderToRemove(manager: manager)
                                toastMessage = manager.lastError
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
            } else {
                toastMessage = manager.lastError
            }
        }
    }

    /// Sends the chosen folder to the Trash and confirms that it went.
    private func removeLibrary(at folder: URL) {
        Task {
            if await manager.removeLegacyLibrary(at: folder) {
                toastMessage = "Moved to the Trash."
            } else {
                toastMessage = manager.lastError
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

/// Update status, downloads and release note links.
private struct UpdatesSettingsTab: View {
    @State private var updateChecker = UpdateChecker.shared
    @State private var isLoadingChangelog = false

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

            if let info = updateChecker.updateInfo, info.isUpdateAvailable {
                Section("Update to v\(info.latestVersion)") {
                    if info.dmgUrl != nil {
                        Button("Download DMG") { updateChecker.downloadDMG() }
                    }
                    if info.zipUrl != nil {
                        Button("Download ZIP") { updateChecker.downloadZIP() }
                    }
                    Button("View on GitHub") { updateChecker.openReleasePage() }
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
        .frame(height: updateChecker.updateInfo?.isUpdateAvailable == true ? 600 : 520)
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

    /// Update state as a short label for the Status row.
    private var statusText: String {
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
