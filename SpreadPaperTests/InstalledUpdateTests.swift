import Foundation
import Testing
@testable import SpreadPaper

/// Noticing a replaced app, and telling an update from a fresh install.
struct InstalledUpdateTests {
    /// Writes an app bundle holding nothing but a version.
    private func makeApp(version: String, in folder: String = "Applications") throws -> URL {
        let app = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/\(folder)/SpreadPaper.app")
        try write(version: version, to: app)
        return app
    }

    private func write(version: String, to app: URL) throws {
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleShortVersionString": version], format: .xml, options: 0
        )
        try plist.write(to: contents.appending(path: "Info.plist"))
    }

    @Test func readsTheVersionOnDiskAgainAfterAReplacement() throws {
        let app = try makeApp(version: "1.14.0")
        defer { try? FileManager.default.removeItem(at: app) }
        #expect(InstalledUpdate.version(ofAppAt: app) == "1.14.0")

        try FileManager.default.removeItem(at: app)
        #expect(InstalledUpdate.version(ofAppAt: app) == nil)

        try write(version: "1.15.0", to: app)
        #expect(InstalledUpdate.version(ofAppAt: app) == "1.15.0")
    }

    // An old build in another folder opened instead of the new one in Applications.
    @Test func findsTheNewestCopyThatIsNewer() throws {
        let old = try makeApp(version: "1.8.0", in: "Build")
        let new = try makeApp(version: "1.15.0")
        let newer = try makeApp(version: "1.16.0")
        let missing = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).app")
        defer { for app in [old, new, newer] { try? FileManager.default.removeItem(at: app) } }

        let copies = [old, newer, missing, new]
        #expect(InstalledUpdate.newerCopy(among: copies, running: "1.8.0") == InstalledCopy(url: newer, version: "1.16.0"))
        #expect(InstalledUpdate.newerCopy(among: [old, new], running: "1.15.0") == nil)
        #expect(InstalledUpdate.newerCopy(among: [], running: "1.15.0") == nil)
    }

    @Test func aCopyInTheTrashIsNotInstalled() throws {
        let trashed = try makeApp(version: "1.15.0", in: ".Trash")
        defer { try? FileManager.default.removeItem(at: trashed) }
        #expect(InstalledUpdate.newerCopy(among: [trashed], running: "1.14.0") == nil)
    }

    @Test func confirmsAnUpdateOnceAndNeverAFreshInstall() {
        #expect(InstalledUpdate.completed(running: "1.16.0", lastRun: "1.15.0", hasCompletedWizard: true) == "1.16.0")
        #expect(InstalledUpdate.completed(running: "1.16.0", lastRun: "1.16.0", hasCompletedWizard: true) == nil)
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: "1.16.0", hasCompletedWizard: true) == nil)
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: nil, hasCompletedWizard: false) == nil)
        // Coming from a version that did not store what ran last.
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: nil, hasCompletedWizard: true) == "1.15.0")
    }

    @Test func homebrewIsRecognisedByTheRunningVersion() throws {
        let missing = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let cask = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: cask.appending(path: "1.14.0"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cask) }

        #expect(InstalledUpdate.isFromHomebrew(running: "1.14.0", folders: [missing, cask]))
        #expect(!InstalledUpdate.isFromHomebrew(running: "1.14.0", folders: [missing]))
        // Installed with Homebrew once, updated with the DMG since.
        #expect(!InstalledUpdate.isFromHomebrew(running: "1.15.0", folders: [cask]))
    }
}
