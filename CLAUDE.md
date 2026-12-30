# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

SpreadPaper is a native macOS app (Swift 6 / SwiftUI) that spreads images across multiple monitors as wallpaper: one static image, a Light & Dark pair, or a time-of-day schedule. Requires macOS 15.0+ (Sequoia); release builds are universal (Intel and Apple silicon). The marketing site lives in its own repository, [spreadpaper/website](https://github.com/spreadpaper/website).

## Build & Run

**macOS App (Xcode):**
```bash
open SpreadPaper.xcodeproj    # Open in Xcode, then Cmd+R to build/run
xcodebuild -scheme SpreadPaper -configuration Debug build       # CLI build
xcodebuild test -scheme SpreadPaper -destination 'platform=macOS'   # Swift Testing suites in SpreadPaperTests/
```

Debug builds have their own bundle identifier, `com.cattlea.SpreadPaper.debug`, so macOS never opens one in place of the installed app. That also gives them their own sandbox container: they start with an empty gallery and leave the installed app's wallpapers alone.

**App icon:** `design/make-icon.swift` renders `design/app-icon-source.png` into every size in `SpreadPaper/Assets.xcassets/AppIcon.appiconset/`.

## Architecture

Source files organized under `SpreadPaper/`. No external packages. Icons are the [Phosphor](https://github.com/phosphor-icons/swift) SVGs the app draws, copied into `Assets.xcassets` as `phosphor-<name>` template images; the whole package would add 70 MB to the download. Add a new one the same way and list it in `IconTintTests`.

### App

- **App/SpreadPaperApp.swift** — App entry point. ZStack with route-based main content and CreationModal overlay. Forces dark appearance, hidden title bar, wizard on first launch, `Settings` scene. `AppDelegate` quits the app with its last window, unless a wallpaper is still going up or `SpaceFollower` runs, because Finder can't replace an app that is open. Checks for updates two seconds after launch and, when the last check is a day old, whenever the app comes forward.

### Theme (Cool Dark design system)

- **Theme/CoolDarkTheme.swift** — Color tokens (`Color.cd*` extensions), `CoolDarkButtonStyle`, `SectionHeader`, and `CoolDarkMetrics`, the dialog, field and type sizes every control is cut to
- **Theme/CoolDarkComponents.swift** — Reusable styled components: `CoolDarkTextField`, `ToastView`, the `.toast(_:)` modifier that floats and clears one, `Image(glyph:)`, which loads a Phosphor glyph from the asset catalog, `Image.cdIcon(_:size:)`, which tints every Phosphor glyph by template rendering, and `HoverReader`, which owns the pointer state a `ButtonStyle` cannot hold
- **Theme/CoolDarkTimeField.swift** — `CoolDarkTimeField`, the row of short menus one wall-clock time is set from, and `TimeFieldMath`, the minutes-since-midnight arithmetic behind it (pure, unit-tested). The menus bridge to `NSPopUpButton` so the digits keep the size the theme gives them
- **Theme/ClockSettings.swift** — `.followsClockSettings()`, which hands the system locale down the view tree and hands it down again when the user changes their region or their 24-Hour Time setting, so written times follow System Settings without a relaunch

### Navigation

- **Navigation/AppNavigation.swift** — `@Observable` navigation model with `AppRoute` enum (wizard/gallery/editor/editorNew), `WallpaperType` enum (owns each kind's title, subtitle, SF Symbol and tint), `GalleryFilter` enum, and the pending image URLs handed to a new editor

### Views

- **Views/WizardView.swift** — 2-step first-run wizard: display count, then an image picker that also accepts drops. One image opens a static editor, several open a dynamic one. "Skip for now" on either step opens the gallery.
- **Views/GalleryView.swift** — Home screen: sidebar filters, search, preset grid, error banner, New Wallpaper button, rename alert and delete confirmation
- **Views/GalleryCardView.swift** — Preset card with thumbnail, type badge and a Rename / Duplicate / Show in Finder / Delete menu
- **Views/CreationModal.swift** — Overlay modal picking the wallpaper type (Static / Light & Dark / Dynamic) before a new preset, with an animated monitor hero, a photo credit, a time readout for the Dynamic schedule and arrow-key navigation
- **Views/EditorView.swift** — Full editor: header, canvas with a floating zoom/fit/flip HUD, and an inspector with type, images, zoom and orientation sections, plus a displays section for bezels that appears only with two or more displays
- **Views/EditorCanvasView.swift** — Monitor canvas rendering with image overlay, drag, zoom, snap and image drops
- **Views/MonitorPreviewView.swift** — Individual monitor outline for the canvas
- **Views/SpreadPhoto.swift** — `PanelSlice`, `SpreadContent` and `SpreadPhoto`: one scene laid out across several illustration panels, each panel clipped to its own part of it. Used by the creation modal hero and the wizard. Also `HeroPhoto`, the two bundled photographs with their attribution, `HeroCrossfade` (pure, unit-tested), the day-to-night loop the Light & Dark hero reads off the wall clock, `HeroDayPhoto` and `HeroDayCycle` (pure, unit-tested), the four photographs the Dynamic hero runs through a day with the hour each stands for, and `HeroClock`, the one instant both loops are read from
- **Views/ScheduleView.swift** — `ScheduleDetailModal`, opened from an editor schedule row: the image it schedules, its name, and the time it starts, set from an hour menu, a minute menu and, where the locale names one, a menu for the half of the day, with the following image named in a sentence beside them. Also `ScheduleEntryText` (pure, unit-tested)
- **Views/SaveDialog.swift** — Overlay that names a preset before Save or Save & Apply
- **Views/SettingsView.swift** — Native Settings window with General (default display gap, plus the import row while an earlier version's wallpapers are waiting and the remove row once they are in) and Updates tabs
- **Views/OnlineImagePicker.swift** — Overlay that searches free photos online, opened from the wizard and the editor. Photos stand in justified rows and load their thumbnail as they scroll into view
- **Views/OnlineImagePreview.swift** — The step after a click: the photo spread over a miniature of the user's displays, its credit, arrow keys to the next one, and the button that downloads the original
- **Views/PhotoSourceButtons.swift** — The two buttons that open those pickers, equal in width, as the wizard, the empty canvas and the inspector show them. Also `DropBadge`, the accent square that marks a drop area
- **Views/PickerOverlay.swift** — What the two image pickers share: the large card, its heading and the picture tile that fades in and names itself under the pointer
- **Views/MacWallpaperPicker.swift** — Overlay with Apple's wallpapers that are on this Mac, opened from the wizard and the editor
- **Views/FindWallpaperLink.swift** — Link under the image pickers in the wizard and the empty editor, to the website's wallpaper size calculator
- **Views/StarBanner.swift** — Gallery banner asking for a GitHub star after two wallpapers went up on every display. Either button retires it, and any other banner goes first
- **Views/UpdateBanner.swift** — `UpdateNotice` (pure, unit-tested), which picks the one update message the gallery shows: macOS blocked the new copy, restart into it, an old copy was opened, updated, or a new version is out. "Later" hides the last one for three days; the sidebar button stays
- **Views/SpaceRunBanner.swift** — Gallery banner counting the desktops an applied wallpaper has reached, with a Stop button, while `SpaceFollower` runs
- **Views/LegacyImport.swift** — Gallery banner offering to bring in wallpapers an earlier version saved, plus the folder picker both it and Settings run

### Services

- **Services/WallpaperManager.swift** — `@Observable` class: screen detection, preset persistence, render orchestration and wallpaper application for all three kinds. Applies are serialized behind `isApplying`
- **Services/SpaceRun.swift** — `SpaceLayout`, the Mission Control desktops parsed from the window server's reply, and `SpaceRun`, which of them still need the wallpaper (both pure, unit-tested). `SpaceReader` makes the call, a private one looked up with `dlsym` because macOS has no public way to list Spaces; when it is missing or its reply changes shape the setting is disabled
- **Services/SpaceFollower.swift** — Opt-in (`AppSettings.appliesToEveryDesktop`): listens for Space changes after an apply, sets the already rendered files once on each desktop, then stops and quits the app if no window is open. A preview never starts it
- **Services/WallpaperRenderer.swift** — Pure, `nonisolated` CGContext rendering of one `RenderSpec` (a `Sendable` placement) plus PNG encoding
- **Services/DynamicWallpaperGenerator.swift** — HEIC dynamic desktop file generation with Apple XMP metadata, time-based and appearance-based (based on wallpapper's reverse engineering)
- **Services/ThumbnailRenderer.swift** — ImageIO downsampling for gallery thumbnails, safe off the main actor
- **Services/GalleryLoading.swift** — The gallery's thumbnail run, with no view of its own. `renderThumbnails` reports one event per job as it goes, `ThumbnailRun.consume` applies each one and gives up on a run that stops moving, and `GalleryLoading` holds the idle wait, the phase rules, the per-card pending rule and the log lines. Pure and unit-tested
- **Services/PresetStore.swift** — Reads and writes the presets JSON, backs up a corrupt file, flags legacy files needing a migration rewrite
- **Services/LegacyDataMigration.swift** — Detects a library left by an unsandboxed build, copies a user-chosen folder into the app's own, and moves it to the Trash on request
- **Services/DisplayLayout.swift** — `Bezel` struct and the frame spacing that pushes displays apart by the bezels between them
- **Services/WallpaperFilenames.swift** — Names of the rendered per-display files, the display ID a name is keyed on, the tests for pre-1.7.1 legacy names, and the folders under `dynamic/` no preset claims any more
- **Services/FilenameUtils.swift** — Stored image filenames (`UUID_original.ext`) and the display name read back out
- **Services/ImageProvider.swift** — `ImageProvider`, the protocol an online photo source conforms to, the `OnlineImage` and `ImagePage` it returns, and `ImageProviders.all`, the list to add a new source to. The picker shows a source menu once there are two. `ImageProviders.areOffered` is off, which hides the search from users, until a source answers reliably: Commons refuses most searches as too busy. A key in this repository is public, so a source with a secret key needs a server in between. Pexels rules out wallpaper apps. Unsplash does too when the app is empty without its photos, but allows its search inside an app with value of its own; get its approval before release
- **Services/WikimediaCommons.swift** — The Wikimedia Commons source: no key, freely licensed files only, limited to what its community marked as featured or quality images. `StartingPhotos.json` in the bundle is the hand-picked list an empty search shows, so opening the picker searches nothing. Pure request building and parsing, unit-tested
- **Services/ImageSearch.swift** — `@Observable` results of one search: paging, retries while a source is busy, and the messages the user reads. Unit-tested against a fake source
- **Services/OnlineImageLoader.swift** — The one `URLSession` online photos go through, with the User-Agent Wikimedia asks for. `RequestPause` holds every request back for as long as a server's `Retry-After` says
- **Services/OnlineImageCache.swift** — Result pages (7 days), thumbnails and originals (30 days) in the caches folder, pruned at launch to 500 MB. `CachedImageProvider` puts it in front of any source
- **Services/PhotoRows.swift** and **Services/DisplayMiniature.swift** — The layout arithmetic of the online picker (pure, unit-tested)
- **Services/MacWallpapers.swift** — Finds Apple's wallpapers that are on this Mac at full size: images macOS ships or downloaded, the light and dark Tahoe images inside a system extension, and downloaded moving landscapes, named by Apple's manifest. Leaves out the `.madesktop` placeholders, and Sequoia and Macintosh, which macOS draws with code. These paths are undocumented, so a missing one adds nothing. Pure over its folders and unit-tested
- **Services/VideoStill.swift** — First frame of a moving wallpaper as an image file, kept in the caches folder. Unit-tested on a generated video
- **Services/ImageFileFilter.swift** — Keeps only local image file URLs from a drop
- **Services/UpdateChecker.swift** — Fetches the latest GitHub release, compares versions, parses CHANGELOG.md for the version and date of each release header, read at the release tag and falling back to `main`. Note bodies are never read, so the Updates tab lists versions and links out to GitHub. Non-2xx replies become a `GitHubStatusError` with plain UI copy
- **Services/InstalledUpdate.swift** — Finds a newer copy of the app on this Mac than the one running: Homebrew replaces the app while it is open, and Spotlight or Siri can open an old copy left in another folder. `UpdateChecker.restart()` opens the newer one by path and quits. Finder refuses to replace an app that is open, which is why the download button quits too. Also tells an update from a fresh install, and spots a Homebrew install. Pure and unit-tested
- **Services/SemanticVersion.swift** — semver 2.0 parsing and ordering; unparseable versions never report an update
- **Services/NSImage+PixelSize.swift** — True pixel size of an `NSImage`, not its point size

### Models

- **Models/SavedPreset.swift** — Preset data model; `kind` derives the `WallpaperType` from `isAppearanceBased` / `isDynamic`, and decoding migrates presets written before `isAppearanceBased`
- **Models/TimeVariant.swift** — One image in a schedule: filename, time of day, and its own offset, scale and flip. Formats times for the user's locale
- **Models/DisplayInfo.swift** — Connected display, identified by `CGDirectDisplayID`, carrying its frame and bezel
- **Models/AppSettings.swift** — Persisted settings: `hasCompletedWizard`, `bezelGap`, per-display `bezelWidths`, `bezelPerDisplay`, `appliesToEveryDesktop`, `successfulApplies` and `hasAnsweredStarBanner` for the star banner

### Key Implementation Details

- **Cool Dark theme** — All UI uses the `Color.cd*` token system and `CoolDarkButtonStyle` for consistent dark styling
- **Route-based navigation** — `AppNavigation.route` drives the entire app flow; no NavigationStack or NavigationSplitView
- Images are stored with `UUID_original.ext` filenames in the app data directory, which the sandbox puts at `~/Library/Containers/<bundle id>/Data/Library/Application Support/SpreadPaper/`; rendered wallpapers go to `wallpapers/`, dynamic HEICs to `dynamic/<presetId>/`
- Per-display files are keyed on `CGDirectDisplayID`, not the screen name, so identical monitors stay distinct: `spreadpaper_wall_{displayID}_{timestamp}.png` and `{displayID}_{timestamp}.heic`
- Files written before 1.7.1 used screen names; they are deleted only once every connected display has a replacement in place, so the live wallpaper is never removed
- A fresh timestamp per apply, static and dynamic alike, is what makes macOS reload the image, and macOS stores a wallpaper path per Space, so each display keeps its newest `WallpaperFilenames.retainedRendersPerDisplay` renders rather than only the one just written. `WallpaperFilenames.removableStaticFiles` and `removableDynamicFiles` decide what the wallpapers directory and a preset directory may lose. Renders keyed on a display that is no longer connected are collected there too, on the same clean-apply gate the legacy names use, so a partial failure never triggers the sweep
- Deleting a preset takes its `dynamic/<presetId>/` folder with it, and a folder left by a preset that is already gone is collected at launch, once the presets file has been read without error
- Rendering runs in a detached task over `Sendable` specs, HEIC encoding inside it; only screen detection and applying touch the main actor
- Bezel compensation spreads the display frames apart by the physical frame widths, per display or uniform (`AppSettings.bezelGap` as the fallback), so a spanned image lines up across the gaps
- Presets are serialized to `spreadpaper_presets.json` in the app support directory, written atomically; a file that fails to decode is moved to `spreadpaper_presets.json.bak` before the error surfaces, so a later save cannot destroy the only copy
- Dynamic desktops use HEIC with Apple's XMP metadata (`h24` time mode, or the light/dark appearance pair). Per-monitor HEICs share the same time metadata so all screens transition together

### App Sandbox

Entitlements: sandbox enabled, user-selected read-write file access, read-only access to `~/Library/Application Support/com.apple.mobileAssetDesktop` and `~/Library/Application Support/com.apple.wallpaper/aerials` (where macOS keeps downloaded wallpapers and moving ones), network client (for update checking, anonymous usage events and the online photo search). App is not code-signed with a paid Apple Developer ID.

A sandboxed build cannot list `~/Library/Application Support/SpreadPaper`, where unsandboxed builds kept their data: `fileExists` succeeds on it, `contentsOfDirectory` fails with `NSCocoaErrorDomain` 257. The user therefore picks that folder in an `NSOpenPanel`, which is what grants access, and `LegacyDataMigration` copies it in. Read-write is what lets the same picked folder be moved to the Trash afterwards.

## Release Process

Automated via GitHub Actions with `release-please`:
- Pushes to `main` trigger release-please to create/update release PRs
- release-please creates the release as a draft (`draft` plus `force-tag-creation`, so the tag exists for the next changelog). `release.yml` publishes it once the DMG and ZIP are attached and puts the install steps above the changes. A release stuck as a draft is built by running that workflow by hand with its tag
- On release, the app is archived with `xcodebuild` and distributed as both DMG and ZIP. With the Developer ID secrets set (`DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD`, `APPLE_API_KEY_P8_BASE64`, `APPLE_API_KEY_ID`, `APPLE_API_ISSUER_ID`) it is signed with the hardened runtime, notarized and stapled, app and DMG both; without them it falls back to an ad-hoc signature
- Version is sourced from `.release-please-manifest.json` and synced into the Xcode project's `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`

## Conventions

- Swift 6 language mode (`SWIFT_VERSION = 6.0`) with default `MainActor` isolation and approachable concurrency, so data-race violations are compile errors
- Wallpaper rendering and gallery thumbnails run in detached tasks over `Sendable` specs; HEIC encoding runs inside the detached render task; everything else is main-actor isolated by default
- async/await for asynchronous work (update checker, rendering); no Combine
- SwiftUI with `@Observable` macro for managers, `@State` for local UI state, `UserDefaults` behind `AppSettings` for persisted settings
- A file under `Views/` declares a view. A helper with a file to itself and nothing to draw belongs under `Services/`; a helper small enough to read beside the one view that uses it stays in that view's file, as `HeroCrossfade` and `ScheduleEntryText` do
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`) and cover the pure helpers, not the views
- Conventional commits (feat/fix/chore) — release-please generates CHANGELOG.md from these
