import Testing
@testable import SpreadPaper

/// The first-run wizard is for people who are new, and shows once.
struct WizardLaunchTests {
    @Test func aNewUserGetsTheWizard() {
        #expect(AppNavigation.needsWizard(hasCompletedWizard: false, hasPresets: false, hasLibraryToImport: false))
    }

    @Test func aFinishedOrSkippedWizardStaysAway() {
        #expect(!AppNavigation.needsWizard(hasCompletedWizard: true, hasPresets: false, hasLibraryToImport: false))
    }

    @Test func savedWallpapersKeepTheWizardAway() {
        #expect(!AppNavigation.needsWizard(hasCompletedWizard: false, hasPresets: true, hasLibraryToImport: false))
    }

    @Test func anEarlierLibraryOpensTheGalleryWhereItCanBeImported() {
        #expect(!AppNavigation.needsWizard(hasCompletedWizard: false, hasPresets: false, hasLibraryToImport: true))
    }
}
