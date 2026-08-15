# Build and Release

`build.sh` compiles all Swift source with the Command Line Tools SDK, creates an arm64 app bundle, copies `Support/Info.plist` and `Nexus/Resources`, signs it, and requires strict verification.

- `./build.sh --test`: creates `build/Release/Nexus-Test.app`.
- `./build.sh --release`: creates `build/Release/Nexus.app`.
- `./build.sh --install`: creates the release and explicitly replaces project-root `Nexus.app`.

The script may remove only generated `.app` bundles below `build/Release`, plus project-root `Nexus.app` when `--install` is requested. It must never touch `data/`.

Use `Nexus Local Signing` when present. The build process cleans bundle-local Finder/File Provider xattrs and validates with `codesign --verify --deep --strict` before reporting success.
