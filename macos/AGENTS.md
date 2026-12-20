# Nexus Agent Guide

## Scope

Nexus is a Swift/SwiftUI/AppKit macOS clipboard manager. Source is this repository: `/Users/manuel/Documents/Nexus`.

## Critical Data Rules

- Never delete `/Users/manuel/Documents/Nexus/data` during a build or cleanup.
- Back up the complete `data/` directory with Nexus stopped before storage work.
- Preserve `Nexus.sqlite`, `-wal`, `-shm`, and `.Nexus_SUPPORT/` together.
- Do not reintroduce automatic deletion of a Core Data store on load failure.

## Architecture

- `AppDelegate.swift`: menu bar item and panel lifecycle.
- `StorageService.swift`: programmatic Core Data model and persistence.
- `ClipboardMonitor.swift`: capture pipeline.
- `PasteStack.swift`: temporary Stack state, paste consumption, selection, deletion.
- `Utilities.swift`: `NexusDragPayload`, `FloatingPanel`, and paste support.
- `ClipItemCard.swift`: main-panel cards.

## Build and Test

```sh
./build.sh --test
./build.sh --release
./build.sh --install
codesign --verify --deep --strict --verbose=2 build/Release/Nexus.app
```

Do not run two Nexus bundles simultaneously: both use the same legacy storage path. Manual UI validation is required for drag targets, menu-bar rendering, Accessibility, and Stack interaction.

## Drag and Drop

Use `NexusDragPayload.provider(for:)` for all clip card drags. It exports native content and an own-process UTI for pinboard membership. Never drag `contentHash` as public text.

`WindowDragHandle` is a transparent AppKit bridge that calls
`window.performDrag(with:)`. It is overlaid on a non-interactive trailing part
of the top chrome, so it never participates in vertical layout or covers clip
rows, traffic lights, or outgoing clip drag and drop.

## Menu Bar Asset

The master icon is `Brand/Icono_nexus.png`. Runtime uses bundled `NexusStatusIcon.png` and `NexusStatusIcon@2x.png`; never load the master by absolute path at runtime. Keep `isTemplate = true` for status-item rendering.

## Versioning and Git

Version and build live in `Support/Info.plist`. Use SemVer and increment `CFBundleVersion` for every release. Commit source, docs, scripts, and required assets. Never commit `data/`, backups, application bundles, or `build/`.
