#!/bin/zsh
# Builds a signed Nexus release with the Swift toolchain from the Command Line Tools.
# (xcodebuild needs full Xcode; this machine only has CLT. The macOS 27
# SDK's @State macro also requires Xcode-only plugins, so we build against
# the newest SDK that works with CLT.)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
case "$ROOT" in
    */Nexus) ;;
    *) print -u2 "ERROR: build.sh must live in the Nexus project root."; exit 1 ;;
esac
[[ -f "$ROOT/Package.swift" && -d "$ROOT/Nexus" && -f "$ROOT/Support/Info.plist" ]] || {
    print -u2 "ERROR: project files are missing; refusing to build."
    exit 1
}

MODE="${1:---release}"
case "$MODE" in
    --release) APP_NAME="Nexus.app"; INSTALL=false ;;
    --test) APP_NAME="Nexus-Test.app"; INSTALL=false ;;
    --install) APP_NAME="Nexus.app"; INSTALL=true ;;
    *)
        print -u2 "Usage: ./build.sh [--release|--test|--install]"
        exit 64
        ;;
esac

SDKS=/Library/Developer/CommandLineTools/SDKs
for candidate in MacOSX26.5.sdk MacOSX26.sdk MacOSX.sdk; do
    if [[ -d "$SDKS/$candidate" ]]; then SDK="$SDKS/$candidate"; break; fi
done
echo "Using SDK: $SDK"

BUILD="$ROOT/build/Release"
APP="$BUILD/$APP_NAME"
# Both paths are derived from the verified project root above. Only generated
# bundles inside build/ are ever removed by this script.
case "$APP" in "$ROOT"/build/Release/*.app) ;; *) exit 1 ;; esac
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

SIGNING_IDENTITY="-"
if security find-identity -v -p codesigning | grep -q "Nexus Local Signing"; then
    SIGNING_IDENTITY="Nexus Local Signing"
else
    echo "AVISO: certificado 'Nexus Local Signing' no encontrado; firmando ad-hoc."
fi

# A Files Provider/Finder process can stamp bundle xattrs moments after a
# copy. Retry the tightly scoped cleanup/sign/verify sequence rather than
# shipping a bundle that fails strict verification.
SIGNED=false
for attempt in 1 2 3; do
    xattr -cr "$APP"
    xattr -d com.apple.fileprovider.fpfs#P "$APP" 2>/dev/null || true
    xattr -d com.apple.macl "$APP" 2>/dev/null || true
    xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
    codesign --force --deep --sign "$SIGNING_IDENTITY" "$APP"
    if codesign --verify --deep --strict --verbose=2 "$APP"; then
        SIGNED=true
        break
    fi
    sleep "$attempt"
done
[[ "$SIGNED" == true ]] || { print -u2 "ERROR: strict code-sign verification failed."; exit 1; }

if [[ "$INSTALL" == true ]]; then
    INSTALL_APP="$ROOT/Nexus.app"
    case "$INSTALL_APP" in "$ROOT/Nexus.app") ;; *) exit 1 ;; esac
    # Installation is explicit so a normal/test build cannot replace the app
    # currently used by the owner.
    rm -rf "$INSTALL_APP"
    ditto "$APP" "$INSTALL_APP"
    sleep 1
    xattr -cr "$INSTALL_APP"
    xattr -d com.apple.fileprovider.fpfs#P "$INSTALL_APP" 2>/dev/null || true
    xattr -d com.apple.macl "$INSTALL_APP" 2>/dev/null || true
    xattr -d com.apple.FinderInfo "$INSTALL_APP" 2>/dev/null || true
    codesign --verify --deep --strict --verbose=2 "$INSTALL_APP"
    echo "Installed: $INSTALL_APP"
fi

echo "OK: $APP"
