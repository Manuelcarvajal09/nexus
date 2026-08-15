# Changelog

All notable changes to Nexus are documented here. The project follows Keep a Changelog style and Semantic Versioning.

## [1.1.0] - 2026-08-15

### Added

- Native outgoing drag and drop for text, URLs, PNG images, and file URLs.
- Persistent clip deletion in Nexus Stack through context menu and Delete/Backspace.
- New template menu bar icon derived from `Brand/Icono_nexus.png`.
- Git baseline, agent guidance, and maintenance documentation.

### Changed

- Main panel drag now exports clip content instead of an internal SHA-256 hash.
- Release build supports separate test, release, and explicit install modes.

### Fixed

- Core Data store-loading failures no longer delete the existing SQLite history.
- Release build retries bundle-local extended-attribute cleanup and requires strict code-sign validation.

## [1.0.0] - 2026-07-05

Initial local release of Nexus.
