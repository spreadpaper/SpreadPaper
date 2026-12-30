import Foundation
import Testing
@testable import SpreadPaper

/// Noticing a replaced app, and telling an update from a fresh install.
struct InstalledUpdateTests {
    /// Writes an app bundle holding nothing but a version.
    private func makeApp(version: String) throws -> URL {
        let app = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).app")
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

    @Test func onlyANewerCopyWaitsForARestart() {
        #expect(InstalledUpdate.waiting(onDisk: "1.15.0", running: "1.14.0") == "1.15.0")
        #expect(InstalledUpdate.waiting(onDisk: "1.14.0", running: "1.14.0") == nil)
        #expect(InstalledUpdate.waiting(onDisk: "1.13.0", running: "1.14.0") == nil)
        #expect(InstalledUpdate.waiting(onDisk: nil, running: "1.14.0") == nil)
    }

    @Test func confirmsAnUpdateOnceAndNeverAFreshInstall() {
        #expect(InstalledUpdate.completed(running: "1.16.0", lastRun: "1.15.0", hasCompletedWizard: true) == "1.16.0")
        #expect(InstalledUpdate.completed(running: "1.16.0", lastRun: "1.16.0", hasCompletedWizard: true) == nil)
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: "1.16.0", hasCompletedWizard: true) == nil)
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: nil, hasCompletedWizard: false) == nil)
        // Coming from a version that did not store what ran last.
        #expect(InstalledUpdate.completed(running: "1.15.0", lastRun: nil, hasCompletedWizard: true) == "1.15.0")
    }

    @Test func homebrewIsRecognisedByItsFolder() {
        let present = FileManager.default.temporaryDirectory
        let missing = present.appending(path: UUID().uuidString)
        #expect(InstalledUpdate.isFromHomebrew(folders: [missing, present]))
        #expect(!InstalledUpdate.isFromHomebrew(folders: [missing]))
    }
}
