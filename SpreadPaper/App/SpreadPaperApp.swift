// SpreadPaper/App/SpreadPaperApp.swift

import SwiftUI

/// Decides what closing the window and opening the app again do.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by the main window, which owns the manager and can open another one.
    var manager: WallpaperManager?
    var openMainWindow: (() -> Void)?
    /// True from the main window opening until it closes, also while it is hidden or minimised.
    var isMainWindowOpen = false
    private var quitAfterApply: Task<Void, Never>?

    /// Quits with the last window, since Finder can't replace an app that is still open.
    /// Stays while a wallpaper is going up or still has desktops to reach.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        guard let manager else { return true }
        if manager.isApplying {
            quitOnceApplied(manager)
            return false
        }
        return manager.spaceFollower.run == nil
    }

    /// Quits after the wallpaper is up, unless a window came back or other desktops still
    /// wait for it. `SpaceFollower` quits by itself once those are done.
    private func quitOnceApplied(_ manager: WallpaperManager) {
        quitAfterApply?.cancel()
        quitAfterApply = Task {
            while manager.isApplying {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
            }
            guard manager.spaceFollower.run == nil, !SpaceFollower.hasOpenWindow else { return }
            NSApp.terminate(nil)
        }
    }

    /// Brings the main window back when the app kept running without it. Settings can be the
    /// only window left, so `hasVisibleWindows` alone doesn't answer that.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let hasNoWindow = !hasVisibleWindows && !sender.isHidden && !sender.windows.contains(where: \.isMiniaturized)
        guard !isMainWindowOpen || hasNoWindow, let openMainWindow else { return true }
        openMainWindow()
        return false
    }
}

/// Entry point: one main window routed by AppNavigation, a Settings scene, and the startup tasks.
@main
struct SpreadPaperApp: App {
    private static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow
    @State private var manager = WallpaperManager()
    @State private var navigation = AppNavigation()
    @State private var settings = AppSettings.shared
    @State private var updateChecker = UpdateChecker.shared

    /// Notes whether this launch follows an update, forces the dark appearance on every window,
    /// Settings included, and drops online photos nobody looked at for a while. A saved wallpaper has its own copy.
    init() {
        NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
        let settings = AppSettings.shared
        let updateChecker = UpdateChecker.shared
        updateChecker.completedVersion = InstalledUpdate.completed(
            running: updateChecker.currentVersion,
            lastRun: settings.lastRunVersion,
            hasCompletedWizard: settings.hasCompletedWizard
        )
        settings.lastRunVersion = updateChecker.currentVersion
        Task.detached(priority: .utility) { OnlineImageCache.prune() }
    }

    var body: some Scene {
        WindowGroup(id: Self.mainWindowID) {
            ZStack {
                mainContent

                if navigation.showCreationModal {
                    CreationModal(navigation: navigation, manager: manager)
                }
            }
            .ignoresSafeArea()
            .frame(minWidth: 900, minHeight: 600)
            .background(Color.cdBgPrimary)
            .followsClockSettings()
            .task {
                await manager.listenForScreenChanges()
            }
            .task {
                await watchForUpdates()
            }
            .task {
                Analytics.shared.track(.appOpened(displayCount: manager.connectedScreens.count))
            }
            .onAppear {
                appDelegate.isMainWindowOpen = true
                appDelegate.manager = manager
                appDelegate.openMainWindow = { openWindow(id: Self.mainWindowID) }
                if !settings.hasCompletedWizard {
                    navigation.route = .wizard
                }
            }
            .onDisappear { appDelegate.isMainWindowOpen = false }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                CheckForUpdatesButton(navigation: navigation)
            }
        }

        Settings {
            SettingsView(manager: manager, navigation: navigation)
        }
    }

    @ViewBuilder
    private var mainContent: some View {
        switch navigation.route {
        case .wizard:
            WizardView(navigation: navigation)
        case .gallery:
            GalleryView(manager: manager, navigation: navigation)
        case .editor(let presetId):
            if let preset = manager.presets.first(where: { $0.id == presetId }) {
                EditorView(manager: manager, navigation: navigation, wallpaperType: preset.kind, presetId: presetId)
            } else {
                GalleryView(manager: manager, navigation: navigation)
            }
        case .editorNew(let type):
            EditorView(manager: manager, navigation: navigation, wallpaperType: type, presetId: nil)
        }
    }

    /// Looks for a new release shortly after launch, and again whenever the app comes forward.
    /// That is also the moment to notice a newer copy that arrived on this Mac meanwhile.
    private func watchForUpdates() async {
        updateChecker.refreshWaitingCopy()
        let activations = NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification)
        Task {
            try? await Task.sleep(for: .seconds(2))
            await updateChecker.checkIfDue()
        }
        for await _ in activations {
            updateChecker.refreshWaitingCopy()
            Task { await updateChecker.checkIfDue() }
        }
    }
}

/// App menu item that looks for a new version and shows the answer in Settings.
private struct CheckForUpdatesButton: View {
    let navigation: AppNavigation
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Check for Updates…") {
            navigation.settingsTab = .updates
            openSettings()
            Task { await UpdateChecker.shared.checkForUpdates() }
        }
    }
}
