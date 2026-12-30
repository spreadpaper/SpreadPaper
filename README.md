<div align="center">
  <img src=".github/assets/app-icon-256.png" alt="SpreadPaper app icon" width="200"/>

  # SpreadPaper

  ### Spread one high-resolution wallpaper across multiple monitors

  [![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
  [![macOS](https://img.shields.io/badge/macOS-15.0%20Sequoia+-blue.svg)](https://www.apple.com/macos/sequoia/)
  [![GitHub release](https://img.shields.io/github/v/release/spreadpaper/SpreadPaper)](https://github.com/spreadpaper/SpreadPaper/releases/latest)

  **Free • Open Source • Native macOS App**

  **[See it in action at spreadpaper.app](https://spreadpaper.app/?utm_source=github&utm_medium=referral&utm_campaign=readme)**

  If SpreadPaper puts one picture across your screens, give it a ⭐. Stars are how other Mac users with more than one monitor find it.
</div>

---

## What is SpreadPaper?

SpreadPaper is a native macOS utility that lets you use a single high-resolution image as a wallpaper that seamlessly spans across all your connected monitors. No more dealing with separate wallpapers for each display or awkward cropping – just drag, position, and apply. One image gives you a static wallpaper, two give you a Light & Dark pair, and a set of images becomes a schedule that shifts through the day on every screen at once.

Perfect for:
- **Multi-monitor setups** with 2, 3, or more displays
- **Ultra-wide panoramic images** that deserve to be displayed in their full glory
- **Creative professionals** who want a cohesive desktop aesthetic
- **Anyone** tired of macOS's limited multi-monitor wallpaper options

## Screenshots

<div align="center">
  <img src=".github/assets/screenshot-gallery.png" alt="SpreadPaper gallery with saved wallpapers" width="800"/>
  <p><em>Every wallpaper you save, filtered by kind, searchable, one click from being applied</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-new-wallpaper-static.png" alt="Choosing the Static wallpaper type" width="800"/>
  <p><em>Static: one image, spread across every display</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-new-wallpaper-light-dark.png" alt="Choosing the Light and Dark wallpaper type" width="800"/>
  <p><em>Light &amp; Dark: one image for light mode, another for dark</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-new-wallpaper-dynamic.png" alt="Choosing the Dynamic wallpaper type" width="800"/>
  <p><em>Dynamic: a schedule of images through the day</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-editor-light-dark.png" alt="Editor with a Light and Dark preset" width="800"/>
  <p><em>Drag, zoom and flip the image across the display layout. Anything the render will crop is dimmed</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-editor-dynamic.png" alt="Editor with a Dynamic schedule of seven images" width="800"/>
  <p><em>Give each time of day its own image, and macOS transitions every display together</em></p>
</div>

<div align="center">
  <img src=".github/assets/screenshot-macos-display-arrangement-sync.png" alt="Display arrangement synchronization" width="800"/>
  <p><em>Automatically syncs with your macOS display arrangement for accurate positioning</em></p>
</div>

## Features

**Three kinds of wallpaper**

🖼️ **Static** – One image, stretched seamlessly across every display

🌓 **Light & Dark** – A light image and a dark one, switched by the macOS appearance

🕑 **Dynamic** – Any number of images on a time-of-day schedule, in sync on every screen

**In the editor**

✨ **Visual positioning** – Drag your image around a live canvas that mirrors your display arrangement

🔄 **Zoom, fit and flip** – Get the crop right from the floating HUD over the bottom of the canvas

📥 **Drag and drop** – Drop images onto the canvas or onto the first-run wizard

🌄 **Free photos** – Search Unsplash without leaving the app and see each photo across your own displays before you download it

🍎 **macOS wallpapers** – No photo at hand? Spread one of the Apple wallpapers already on your Mac across your displays, including Tahoe and a still of any moving landscape you downloaded

📏 **Bezel compensation** – With two or more displays, set each monitor's frame width so the image lines up across the gaps

🎯 **Preview** – Put the wallpaper on your screens before you commit to saving it

**Your library**

💾 **Presets** – Save a configuration and reapply it from the gallery in one click

🔍 **Filter and search** – Narrow the gallery by type or by name

🗂️ **Duplicate, rename, show in Finder** – Manage presets from the card menu

🧭 **First-run wizard** – Detects your displays and gets you to an image in two steps

🗄️ **Every desktop** – If you use several Mission Control desktops, turn on **Set the wallpaper on every desktop** in Settings. A wallpaper you apply then goes on each one the first time you switch to it, and SpreadPaper stays open only until they all have it. Off by default

⬇️ **Updates** – SpreadPaper tells you when a new version is out, walks you through installing it and restarts into it

🔒 **Anonymous usage stats** – Shows us which features people use, so we know what to improve. Turn it off in Settings. See [Privacy](#privacy)

## 📥 Download & Installation

**[Download SpreadPaper.dmg](https://github.com/spreadpaper/SpreadPaper/releases/latest/download/SpreadPaper.dmg)** (always the latest version)

**Or install with [Homebrew](https://brew.sh):**

```bash
brew install --cask spreadpaper/tap/spreadpaper
```

`brew upgrade` keeps it current. The first-launch steps below still apply, because Homebrew downloads the same release.

Because SpreadPaper is a free, open-source project and not signed with a paid Apple Developer ID ($99/year), macOS Gatekeeper will flag it on the first launch. **This is normal behavior for FOSS apps.**

1. **Download** `SpreadPaper.dmg` with the link above.
2. **Open** the DMG and drag **SpreadPaper** to your **Applications** folder.
3. **Let macOS know the app is safe**, either way round:
   - **In System Settings.** Open SpreadPaper. macOS says it cannot verify the app is free of malware, and the dialog offers only **Done** and **Move to Trash**, so click **Done**. Go to **System Settings > Privacy & Security**, scroll to the bottom, and next to the line saying SpreadPaper was blocked click **Open Anyway**, then confirm with **Open**.
   - **In Terminal**, if you would rather not see the warning at all. Run this before the first launch:
     ```bash
     xattr -dr com.apple.quarantine /Applications/SpreadPaper.app
     ```
4. **Launch SpreadPaper** normally.

*You only need to do this once per version. Future launches will work normally.*

**Updating by hand?** Quit SpreadPaper (⌘Q) before you replace it. Finder can't replace an app that is still open, and up to version 1.14 closing the window leaves it running. If you still see the old version afterwards, there is an older copy in another folder: open SpreadPaper from Applications and delete the other one.

> On macOS 15 Sequoia and later, Control-clicking the app and choosing **Open** no longer gets past this warning. Apple removed that shortcut, so use one of the two routes above.

## How to Use

1. **First launch** opens a wizard that counts your displays. Drop images on it, browse for them or pick a macOS wallpaper, and it takes you straight to the editor. No image at hand? Choose **Skip for now** and create a wallpaper later.
2. **Later launches** open the gallery. Click **New Wallpaper** (⌘N) and pick Static, Light & Dark or Dynamic.
3. **Position your image** by dragging it on the canvas, and zoom, fit or flip it from the HUD floating over the bottom of the canvas.
4. **Set the times** on a Dynamic wallpaper by clicking a schedule row in the inspector and choosing when that image starts.
5. **Click "Save & Apply"**, name the preset, and it goes up on every monitor.

## Show off your setup

Got SpreadPaper running across your monitors? Post a photo of your desk in the [Show and tell](https://github.com/spreadpaper/SpreadPaper/discussions/categories/show-and-tell) discussions. Real photo, not a screenshot, so everyone can see how the image crosses the frames. Add the wallpaper if you can share it, and mention anything you tweaked to get it lined up.

[Create a Show and tell post](https://github.com/spreadpaper/SpreadPaper/discussions/new?category=show-and-tell)

With your permission, a few setups will be featured on the SpreadPaper website, credited by GitHub handle.

## Privacy

SpreadPaper sends a few anonymous usage events. They tell us how many people use the app and which wallpaper kinds they set, so we know what to fix and build next. To stop them, turn off **Share anonymous usage data** in Settings > General.

### What we do with the data

- Count how many Macs run SpreadPaper each week and how many still use it a month later.
- See which app and macOS versions are in use, so we know when it is safe to drop support for an old one.
- See which wallpaper kinds people set and how often setting one fails, so we know which features to fix and improve first.

### What we don't do

- We don't sell the data or share it with anyone. Only the SpreadPaper maintainers can see it, in PostHog, which stores it for us.
- We don't show ads or track you in other apps or on websites.
- We don't link the data to you. There is no account, no name, no email and no IP address in it, so we couldn't tell who you are even if we wanted to.
- We don't send your images, file names or display names.

### When you look for a photo online

**Find a photo online** sends your search words to spreadpaper.app, which asks Unsplash and keeps the results for a while, without noting who searched. The photos themselves load from Unsplash, which then sees your IP address, as on its own website. If you use a photo, Unsplash is told which one, so the photographer gets the credit. Its [privacy policy](https://unsplash.com/privacy) covers the rest. If you never open the search, none of this happens.

### Every usage event that is sent

| Event | When | Properties |
|---|---|---|
| `app_opened` | Once per launch | Number of displays |
| `wizard_completed` | First-run wizard finished | Number of images picked |
| `wallpaper_applied` | A wallpaper is set | Kind (static, light/dark, dynamic), number of displays and images, whether it succeeded |

Every event also carries the app version, the macOS version, the CPU architecture (Intel or Apple silicon) and a random ID created on your Mac. That ID is not tied to you, your Apple account or your hardware.

Events go to [PostHog](https://posthog.com) (US cloud). Version 1.15.0 and older send them straight to `us.i.posthog.com`. Newer versions send them to `spreadpaper.app`, which passes them on to PostHog, so a firewall on your Mac asks about an address you recognize. Block the address your version uses and nothing is sent; the app works the same without it. PostHog is set up to keep no profile of you and to skip location lookups, and the project does not store IP addresses. Turning sharing off deletes the random ID, so anything sent after you turn it back on can't be linked to what was sent before. Debug builds, and builds without an API key such as forks, send nothing. The code is in [`Analytics.swift`](SpreadPaper/Services/Analytics.swift), so you can check all of this yourself.

## Requirements

- macOS 15.0 (Sequoia) or later
- Intel or Apple silicon Mac
- Multiple monitors (recommended, but works with single displays too)

> **Note:** Release builds are universal, so the same download runs natively on Intel and Apple silicon Macs. Development and testing happen on Apple silicon with macOS Sequoia (15.0+). If you want support for an older macOS version, please [open a feature request](https://github.com/spreadpaper/SpreadPaper/issues).

## Building from Source

```bash
# Clone the repository
git clone https://github.com/spreadpaper/SpreadPaper.git
cd SpreadPaper

# Open in Xcode
open SpreadPaper.xcodeproj

# Build and run (⌘R)
```

## Contributing

Contributions are welcome! Feel free to:
- [Download the latest release](https://github.com/spreadpaper/SpreadPaper/releases/latest)
- [Report bugs](https://github.com/spreadpaper/SpreadPaper/issues)
- [Request features](https://github.com/spreadpaper/SpreadPaper/issues)
- [Share your setup](https://github.com/spreadpaper/SpreadPaper/discussions/new?category=show-and-tell)
- Star the repo, so more people with several monitors find it
- Submit pull requests

## License

SpreadPaper is free and open source software licensed under the [MIT License](LICENSE).

Bundled third-party material — the hero photograph, the icon set and the dynamic desktop format — is listed in [CREDITS.md](CREDITS.md).
