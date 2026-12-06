<p align="center">
  <img src="docs/icon.png" width="128" alt="Tidy app icon">
</p>

<h1 align="center">Tidy</h1>

<p align="center">
  A native macOS cleaner and system monitor, built with SwiftUI.<br>
  Find junk, large files, duplicates and app leftovers, then clean them up safely.
</p>

<p align="center">
  <a href="https://github.com/Gokulakrishnxn/Tidy/releases/latest"><img src="https://img.shields.io/github/v/release/Gokulakrishnxn/Tidy?label=download&color=8a4bf0" alt="Download"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-555" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-f05138" alt="SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-2ea44f" alt="MIT License"></a>
</p>

<p align="center">
  Free and open source under the MIT License.
</p>

<p align="center">
  <img src="docs/smart-scan.jpg" width="820" alt="Smart Scan results">
</p>

---

## Features

| Module | What it does |
| --- | --- |
| **Smart Scan** | One click to check for junk and see Trash size and system health at a glance. |
| **System Junk** | Finds user caches, logs, crash reports, Xcode DerivedData and device support files, and Homebrew / npm / pip / Yarn / CocoaPods / Gradle caches. |
| **Large & Old Files** | Lists big files in your home folder, with a filter for files you haven't opened in a year. |
| **Duplicates** | Finds byte-for-byte identical files (size → partial hash → full SHA-256). Always keeps at least one copy. |
| **Uninstaller** | Removes an app together with its leftovers in `~/Library` (support files, caches, preferences, containers, logs and more). |
| **Startup Items** | Shows launch agents and daemons that run at login, and lets you stop and remove your own. |
| **Trash** | Shows how much space the Trash uses and empties it. |
| **Performance** | Live CPU, memory and disk gauges, two-minute history charts, and the apps using the most memory, with a Quit button. |
| **Menu bar** | A compact CPU / memory / disk monitor that's always one click away. |

### Safe by default

- **Nothing is removed until you review it.** Every scan shows its results first.
- **Cleaned items go to the Trash**, so you can put anything back. You can switch to permanent deletion in **Settings**.
- **Uninstalled apps always go to the Trash**, whatever the setting.
- Protected system caches and apps on the read-only system volume (such as Safari) are never touched.
- Large files and duplicates start **unselected**; only junk is pre-selected.

<p align="center">
  <img src="docs/scanning.jpg" width="49%" alt="Scanning animation">
  <img src="docs/performance.jpg" width="49%" alt="Performance monitor">
</p>

---

## Install

### Option 1: Download (easiest)

1. Download **Tidy.dmg** from [gokulakrishnan.dev/projects/tidy](https://www.gokulakrishnan.dev/projects/tidy) or the [latest release](https://github.com/Gokulakrishnxn/Tidy/releases/latest).
2. Open it and **drag Tidy into Applications**.
3. **The first time only**, macOS will say it can't verify the developer, because Tidy is free and
   isn't notarized with a paid Apple Developer account. To open it:
   - **Right-click Tidy.app → Open → Open**, or
   - try to open it, then go to **System Settings → Privacy & Security** and click **Open Anyway**.

   After that it opens normally. Prefer not to trust a downloaded build? Build it yourself (below).

### Option 2: Build the DMG yourself

```bash
git clone https://github.com/Gokulakrishnxn/Tidy.git
cd Tidy
./scripts/build-release.sh
```

This creates:

- `dist/Tidy.app`, a universal (Apple Silicon + Intel) Release build
- `dist/Tidy-<version>.dmg`, a disk image

Open the DMG and **drag Tidy into Applications**.

### Option 3: Run from Xcode

```bash
xcodegen generate
open Tidy.xcodeproj
```

Press **⌘R** to build and run.

### Requirements

- macOS 14 Sonoma or later
- Xcode 16 or later (to build)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

A copy you build yourself opens normally. Copy it to a different Mac and you'll get the same
first-launch prompt as the download (see Option 1).

---

## Permissions

| Permission | Why | How to grant |
| --- | --- | --- |
| **Full Disk Access** (recommended) | macOS hides some caches and the Trash from apps without it. | Click **Open Settings** in the banner, or go to **System Settings → Privacy & Security → Full Disk Access** and turn on Tidy. |
| **Desktop / Documents / Downloads** | To look for large files, duplicates and old installers. | macOS asks the first time you scan. |
| **Automation (Finder)** | Fallback for emptying the Trash when direct access is blocked. | macOS asks the first time it's needed. |

Tidy runs outside the App Sandbox because a cleaner needs to read `~/Library`. That also means it can't be distributed through the Mac App Store as is.

---

## Project structure

```
Tidy/
├── App/
│   ├── TidyApp.swift        # App entry, window, sidebar navigation, Settings
│   └── AppState.swift       # Observable state: runs scans and cleaning off the main thread
├── Core/
│   ├── Models.swift         # Items, modules, phases, formatting, theme colors
│   ├── FileSizer.swift      # Folder sizing, Cleaner (trash/delete), permission checks
│   └── SystemStats.swift    # CPU / memory / disk sampling via Mach APIs, history
├── Scanners/
│   ├── JunkScanner.swift        # Caches, logs, Xcode and developer caches, installers
│   ├── LargeFileScanner.swift   # Home-folder walk for big / old files
│   ├── DuplicateScanner.swift   # Size → partial hash → SHA-256 matching
│   ├── AppScanner.swift         # Installed apps, leftovers, Trash
│   └── StartupScanner.swift     # Launch agents / daemons
├── Views/
│   ├── Components.swift     # Headers, cards, action bar, gauges, shared layout
│   ├── Motion.swift         # Scan orb, glow ring, particle burst, count-up, transitions
│   ├── CleanupViews.swift   # Smart Scan, System Junk, Large Files, Trash
│   ├── AppViews.swift       # Uninstaller, Performance, menu bar panel
│   └── FeatureViews.swift   # Duplicates, Startup Items, live charts
└── Assets.xcassets          # App icon
scripts/build-release.sh     # Release build + DMG
project.yml                  # XcodeGen project definition
```

`Tidy.xcodeproj` is generated from `project.yml`. Edit `project.yml` and run `xcodegen generate` instead of changing project settings in Xcode.

---

## Tech

- **SwiftUI** with the Observation framework (`@Observable`), `NavigationSplitView`, Swift Charts and SF Symbols effects
- **Concurrency**: scans run in detached tasks and stream progress back to the main actor
- **System APIs**: `host_statistics64` for memory, `host_statistics` for CPU load, `proc_pid_rusage` for per-app memory, `FileManager` resource keys for on-disk sizes
- **CryptoKit** SHA-256 for duplicate detection
- Dark-mode-only interface with module-tinted gradients and spring animations

---

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for how to build,
test and submit changes.

## License

Tidy is free and open-source software, released under the [MIT License](LICENSE).
You can use, copy, modify and distribute it, including commercially, as long as the copyright
notice is kept.

Tidy is an independent project and isn't affiliated with any other Mac cleaning app.
