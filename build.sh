#!/bin/zsh
# Builds Nexus.app with the Swift toolchain from the Command Line Tools.
# (xcodebuild needs full Xcode; this machine only has CLT. The macOS 27
# SDK's @State macro also requires Xcode-only plugins, so we build against
# the newest SDK that works with CLT.)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SDKS=/Library/Developer/CommandLineTools/SDKs
for candidate in MacOSX26.5.sdk MacOSX26.sdk MacOSX.sdk; do
    if [[ -d "$SDKS/$candidate" ]]; then SDK="$SDKS/$candidate"; break; fi
done
echo "Using SDK: $SDK"

BUILD="$ROOT/build/Release"
APP="$BUILD/Nexus.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SOURCES=($(find "$ROOT/Nexus" -name '*.swift' | sort))

swiftc \
    -O -swift-version 5 \
    -target arm64-apple-macos14.0 \
    -sdk "$SDK" \
    -parse-as-library \
    -module-name Nexus \
    "${SOURCES[@]}" \
    -o "$APP/Contents/MacOS/Nexus"

cp "$ROOT/Support/Info.plist" "$APP/Contents/Info.plist"
echo -n 'APPL????' > "$APP/Contents/PkgInfo"

# App icon + brand images (menu bar icon, wordmark) used at runtime.
cp "$ROOT/Nexus/Resources/"*.icns "$ROOT/Nexus/Resources/"*.png "$APP/Contents/Resources/"

xattr -cr "$APP"
# Finder sometimes stamps a FinderInfo attribute on the bundle folder itself
# (e.g. after generating a preview of the new AppIcon.icns) right after the
# recursive clear above — codesign refuses to sign a bundle carrying it.
xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
# Stable local identity ("Nexus Local Signing", self-signed cert in the
# login keychain): the signature no longer changes between builds, so the
# Accessibility grant persists. Falls back to ad-hoc if the cert is gone.
if security find-identity -v -p codesigning | grep -q "Nexus Local Signing"; then
    codesign --force --deep --sign "Nexus Local Signing" "$APP"
else
    echo "AVISO: certificado 'Nexus Local Signing' no encontrado; firmando ad-hoc."
    codesign --force --deep --sign - "$APP"
fi

# Final copy at the documented location.
rm -rf "$ROOT/Nexus.app"
cp -R "$APP" "$ROOT/Nexus.app"

echo "OK: $ROOT/Nexus.app"
