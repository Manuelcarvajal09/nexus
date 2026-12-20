# Nexus

Nexus is a local macOS clipboard manager and menu bar utility. It captures text, URLs, images, and file references, keeps a searchable history, and provides pinboards plus a temporary Nexus Stack collection session.

## Features

- Clipboard capture every 0.5 seconds with SHA-256 deduplication.
- Text, URL, image, and file-reference history backed by Core Data/SQLite.
- Searchable main panel, pinboards, themes, global shortcuts, and launch at login.
- Nexus Stack: collect clips in a temporary FIFO or LIFO session, then paste them in order.
- Native outgoing drag and drop for text, URLs, PNG images, and file URLs.
- Persistent clip deletion from the main panel and Nexus Stack.

## Requirements

- macOS 14.0 or later.
- Apple Silicon (`arm64`).
- Xcode Command Line Tools. Full Xcode is optional.
- Accessibility permission for synthetic paste and Nexus Stack paste detection.

## Installation

Build and explicitly install the release bundle:

```sh
cd /Users/manuel/Documents/Nexus
./build.sh --install
open /Users/manuel/Documents/Nexus/Nexus.app
```

The first launch may require granting Nexus Accessibility access in System Settings.

## Architecture

Nexus uses Swift and SwiftUI hosted by AppKit. `AppDelegate` owns the menu bar item and non-activating `FloatingPanel` windows. `ClipboardMonitor` polls `NSPasteboard`; `StorageService` persists clips through Core Data to SQLite; `PasteService` writes data back to the pasteboard and optionally sends `Cmd-V`.

## Project Structure

```text
Nexus/
├── Nexus/                 Swift source
│   ├── App/               App lifecycle and global hotkeys
│   ├── Models/            Core Data managed objects
│   ├── Services/          Clipboard, storage, themes, link previews
│   ├── Utilities/         Floating panel, paste, drag providers
│   ├── Views/             Main panel, Stack, settings, components
│   └── Resources/         Bundled runtime resources
├── Brand/                 Source branding assets
├── Support/Info.plist     Bundle identity and version
├── build.sh               Reproducible release build
└── docs/                  Maintenance documentation
```

## Clipboard Pipeline

`ClipboardMonitor` observes `NSPasteboard.changeCount`, skips concealed and optionally password-manager clipboard content, then captures files, images, URLs, or text in that order. `StorageService.capture` deduplicates by SHA-256: recopying identical content updates its timestamp and source metadata rather than creating a duplicate row.

## Nexus Stack

Open Stack with `Shift-Cmd-C`. It starts empty, collects new clipboard captures, and arms the next clip on the system pasteboard. Real `Cmd-V` consumes clips FIFO by default or LIFO when reversed. Stack state is temporary and resets when closed.

Select a Stack row by clicking it. Right-click and choose **Eliminar**, or press Delete/Backspace, to remove the clip persistently from Core Data and SQLite. `Constants.maxStackItems` remains a legacy unused constant; the current collection session is intentionally not capped.

Both borderless panels overlay a transparent native AppKit drag handle on the trailing part of their top chrome, beside the traffic lights. The overlay does not affect vertical layout. Drag there to move the panel; clip rows remain reserved for clip selection and drag-and-drop.

## Drag and Drop

`NexusDragPayload` creates the single source of truth for card drag providers.

- Text: `NSString`.
- URL: `NSURL` plus text fallback.
- Image: PNG data.
- File: native file URL for the first captured file reference.

An internal custom UTI is included only for pinboard drops. External applications receive real content, never Core Data IDs or content hashes.

## Menu Bar

`AppDelegate.setUpStatusItem()` loads `NexusStatusIcon` and marks it as a template image so macOS handles light, dark, and highlighted status-item appearances.

- Master asset: `Brand/Icono_nexus.png`.
- Derived runtime assets: `Nexus/Resources/NexusStatusIcon.png` (18x18) and `NexusStatusIcon@2x.png` (36x36).
- `build.sh` copies runtime resources into `Nexus.app`; the app never loads the master asset by absolute path.

## Storage

Current production storage is deliberately preserved at:

```text
/Users/manuel/Documents/Nexus/data/
```

The main store is `Nexus.sqlite`; retain its `-wal`, `-shm`, and `.Nexus_SUPPORT/` siblings. This hardcoded location is legacy architecture and must not be moved without a deliberate migration. If Core Data cannot open the store, Nexus logs the error and preserves the files rather than deleting history.

## Preferences

Preferences, window frames, hotkeys, theme, and login setting are stored at:

```text
~/Library/Preferences/mx.com.storem.nexus.plist
```

## Backup and Restore

Quit Nexus before either operation.

```sh
ditto data data-backup-manual-YYYYMMDD-HHMMSS
```

To restore, quit Nexus and replace `data/` with a complete backup copy. Do not restore only the SQLite file when a WAL, SHM, or `.Nexus_SUPPORT/` directory is present.

## Build and Release

```sh
./build.sh --test     # build a separate Nexus-Test.app
./build.sh --release  # build build/Release/Nexus.app
./build.sh --install  # build, strict-verify, then explicitly replace Nexus.app
```

The script builds with `swiftc`, bundles resources, clears bundle-only Finder/File Provider xattrs, signs with `Nexus Local Signing` when available, and requires `codesign --verify --strict` to pass.

## Updating and Uninstalling

Use `./build.sh --install` only after validating `--test` or `--release`. Removing only `Nexus.app` does not remove history or preferences. To fully uninstall, quit Nexus and manually remove the app, data directory, and preferences only after taking a backup.

## Troubleshooting

- Stack does not consume pastes: verify Accessibility permission and stable signing identity.
- Automatic paste only copies: grant Accessibility permission.
- Build fails strict signing: rerun `./build.sh --release`; the script retries bundle-local xattr cleanup.
- Store cannot open: do not delete `data/`; preserve it and restore from a verified backup if necessary.

See `docs/` and `AGENTS.md` for maintenance details.
