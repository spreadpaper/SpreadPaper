import AppKit
import os

/// Rendered files the last apply put on the displays, kept so another desktop can get the same ones.
struct AppliedWallpaper {
    let files: [CGDirectDisplayID: URL]
    let options: [NSWorkspace.DesktopImageOptionKey: Any]
    /// Displays the files were rendered for. They fit no other arrangement.
    let displays: [Display]

    struct Display: Equatable {
        let id: CGDirectDisplayID
        let frame: CGRect
        let scale: CGFloat
    }

    /// The displays connected now, read fresh because the app's own list pauses with its window.
    static func connectedDisplays() -> [Display] {
        NSScreen.screens
            .map { Display(id: DisplayInfo(screen: $0).displayID, frame: $0.frame, scale: $0.backingScaleFactor) }
            .sorted { $0.id < $1.id }
    }
}

/// Puts an applied wallpaper on the user's other desktops, each the first time they switch to it.
/// Runs only when the setting is on, and only until every desktop has the wallpaper.
/// Then it stops listening, and quits the app if no window is open.
@Observable
final class SpaceFollower {
    /// Desktops still waiting, or nil while nothing is being followed.
    private(set) var run: SpaceRun?

    @ObservationIgnored private var wallpaper: AppliedWallpaper?
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var visit: Task<Void, Never>?
    @ObservationIgnored private var activity: (any NSObjectProtocol)?

    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SpreadPaper", category: "spaces")

    /// Time the switch gets to finish before the desktop on screen is read.
    private static let settleTime: Duration = .milliseconds(200)
    /// Time macOS gets to store the last wallpaper before the app quits.
    private static let quitDelay: Duration = .seconds(1)

    /// Whether this macOS says which desktops exist, which the whole feature rests on.
    static var isAvailable: Bool { SpaceReader.read() != nil }

    /// Starts over with a wallpaper that was just applied to the desktops on screen.
    func follow(_ wallpaper: AppliedWallpaper) {
        stop()
        guard let layout = SpaceReader.read() else {
            logger.error("Desktops can't be read, so the wallpaper stays on the current one")
            return
        }
        let run = SpaceRun(appliedOn: layout)
        guard !run.isFinished else { return }
        self.run = run
        self.wallpaper = wallpaper
        // Keeps App Nap from holding back a switch while the window is closed. The Mac can still sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Setting the wallpaper on each desktop"
        )
        listener = Task { [weak self] in
            let center = NSWorkspace.shared.notificationCenter
            for await _ in center.notifications(named: NSWorkspace.activeSpaceDidChangeNotification) {
                self?.desktopChanged()
            }
        }
    }

    /// Leaves the remaining desktops as they are.
    func stop() {
        listener?.cancel()
        listener = nil
        visit?.cancel()
        visit = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        wallpaper = nil
        run = nil
    }

    /// Waits for the switch to settle; a newer one replaces it.
    private func desktopChanged() {
        visit?.cancel()
        visit = Task { [weak self] in
            try? await Task.sleep(for: Self.settleTime)
            guard !Task.isCancelled else { return }
            self?.setOnCurrentDesktops()
        }
    }

    /// Sets the wallpaper on each display whose desktop still needs it.
    private func setOnCurrentDesktops() {
        guard var run, let wallpaper else { return }
        // A display is missing or moved, often because the Mac just woke. Wait until it is back.
        guard AppliedWallpaper.connectedDisplays() == wallpaper.displays, let before = SpaceReader.read() else { return }

        run.forgetRemoved(in: before)
        let wanted = run.displaysToSet(in: before)
        var set: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            let id = DisplayInfo(screen: screen).displayID
            guard wanted.contains(id), let file = wallpaper.files[id] else { continue }
            guard FileManager.default.fileExists(atPath: file.path) else {
                logger.info("The wallpaper's files are gone, so the other desktops keep theirs")
                stop()
                return
            }
            do {
                try NSWorkspace.shared.setDesktopImageURL(file, for: screen, options: wallpaper.options)
                set.insert(id)
            } catch {
                logger.error("Setting the wallpaper on another desktop failed: \(error, privacy: .public)")
            }
        }
        if let after = SpaceReader.read() {
            run.markSet(set, before: before, after: after)
        }
        self.run = run
        if run.isFinished { finish() }
    }

    /// Stops listening, and quits when the app was only still open for this.
    private func finish() {
        stop()
        guard !Self.hasOpenWindow else { return }
        Task {
            try? await Task.sleep(for: Self.quitDelay)
            // The user may have opened a window or applied another wallpaper meanwhile.
            guard run == nil, !Self.hasOpenWindow else { return }
            NSApp.terminate(nil)
        }
    }

    /// True while any window is open, minimised and hidden ones included: an editor may hold unsaved work.
    static var hasOpenWindow: Bool {
        NSApp.isHidden || NSApp.windows.contains { ($0.isVisible || $0.isMiniaturized) && $0.canBecomeMain }
    }
}
