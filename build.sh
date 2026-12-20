#!/bin/bash
# Build SlowQuitApps for macOS 11.0+ (Universal 2: arm64 + x86_64) without Xcode.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

# Build and sign in a local staging directory. Cloud-synced folders such as
# Desktop can re-attach FinderInfo xattrs to .app bundles while signing, which
# makes codesign verification fail. Install the finished bundle afterwards.
STAGING="$(mktemp -d "${TMPDIR:-/tmp}/sqa-build.XXXXXX")"
cleanup() { rm -rf "$STAGING"; }
trap cleanup EXIT

APP="$STAGING/SlowQuitApps.app"
LAUNCHER="$APP/Contents/Library/LoginItems/SlowQuitAppsLauncher.app"

echo "==> Preparing staging directory"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" \
         "$LAUNCHER/Contents/MacOS"

COMMON_FLAGS=(
    -fobjc-arc
    -fmodules
    -O2
    -Wall
    -Wextra
    -Wno-deprecated-declarations
    -mmacosx-version-min=11.0
    -isysroot "$SDK"
)
FRAMEWORKS=(
    -framework Cocoa
    -framework Carbon
    -framework ApplicationServices
    -framework ServiceManagement
    -framework QuartzCore
    -framework UniformTypeIdentifiers
)

echo "==> Building app icon"
ICONSET="$STAGING/AppIcon.iconset"
mkdir -p "$ICONSET"
ICON_SRC="$ROOT/SlowQuitApps/Images.xcassets/AppIcon.appiconset"
cp "$ICON_SRC/16pt@1x.png" "$ICONSET/icon_16x16.png"
cp "$ICON_SRC/16pt@2x.png" "$ICONSET/icon_16x16@2x.png"
cp "$ICON_SRC/32pt@1x.png" "$ICONSET/icon_32x32.png"
cp "$ICON_SRC/32pt@2x.png" "$ICONSET/icon_32x32@2x.png"
cp "$ICON_SRC/128pt@1x.png" "$ICONSET/icon_128x128.png"
cp "$ICON_SRC/128pt@2x.png" "$ICONSET/icon_128x128@2x.png"
cp "$ICON_SRC/256pt@1x.png" "$ICONSET/icon_256x256.png"
cp "$ICON_SRC/256pt@2x.png" "$ICONSET/icon_256x256@2x.png"
cp "$ICON_SRC/512pt@1x.png" "$ICONSET/icon_512x512.png"
cp "$ICON_SRC/512pt@2x.png" "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

echo "==> Compiling SlowQuitApps (arm64 + x86_64)"
xcrun clang "${COMMON_FLAGS[@]}" \
    -arch arm64 -arch x86_64 \
    "${FRAMEWORKS[@]}" \
    "$ROOT/SlowQuitApps/main.m" \
    "$ROOT/SlowQuitApps/SQAAppDelegate.m" \
    "$ROOT/SlowQuitApps/SQAAutostart.m" \
    "$ROOT/SlowQuitApps/SQADialogs.m" \
    "$ROOT/SlowQuitApps/SQAOverlayView.m" \
    "$ROOT/SlowQuitApps/SQAOverlayWindowController.m" \
    "$ROOT/SlowQuitApps/SQAPreferences.m" \
    "$ROOT/SlowQuitApps/SQAPreferencesWindowController.m" \
    "$ROOT/SlowQuitApps/SQAQResolver.m" \
    -o "$APP/Contents/MacOS/SlowQuitApps"

echo "==> Compiling SlowQuitAppsLauncher (arm64 + x86_64)"
xcrun clang "${COMMON_FLAGS[@]}" \
    -arch arm64 -arch x86_64 \
    -framework Cocoa \
    "$ROOT/SlowQuitAppsLauncher/main.m" \
    -o "$LAUNCHER/Contents/MacOS/SlowQuitAppsLauncher"

echo "==> Assembling app bundles"
cp "$ROOT/SlowQuitApps/SlowQuitApps-Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/SlowQuitAppsLauncher/Info.plist" "$LAUNCHER/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
plutil -lint "$LAUNCHER/Contents/Info.plist" >/dev/null

# Copy localization resources (.lproj) into the app bundle.
for lproj in "$ROOT"/SlowQuitApps/*.lproj; do
    [ -d "$lproj" ] || continue
    ditto "$lproj" "$APP/Contents/Resources/$(basename "$lproj")"
done
# CFBundleLocalizations: declare supported languages explicitly.
/usr/libexec/PlistBuddy -c 'Add :CFBundleLocalizations array' "$APP/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :CFBundleLocalizations:0 string en' "$APP/Contents/Info.plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c 'Add :CFBundleLocalizations:1 string zh-Hans' "$APP/Contents/Info.plist" 2>/dev/null || true

echo "==> Signing"
find "$APP" -name '*.dSYM' -type d -prune -exec rm -rf {} +
xattr -cr "$APP" 2>/dev/null || true

# Prefer a stable code-signing identity (e.g. a self-signed certificate named
# "SlowQuitApps Dev") so that TCC grants such as Accessibility survive
# rebuilds; ad-hoc signing changes on every build and invalidates them.
SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/SlowQuitApps Dev/{print $2; exit}')"
if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> Signing with identity: $SIGN_IDENTITY"
    codesign --force --sign "$SIGN_IDENTITY" "$LAUNCHER"
    codesign --force --sign "$SIGN_IDENTITY" "$APP"
else
    echo "==> No code-signing identity found, falling back to ad-hoc"
    codesign --force --sign - "$LAUNCHER"
    codesign --force --sign - "$APP"
fi

echo "==> Verifying"
codesign --verify --deep --strict "$APP"
lipo -info "$APP/Contents/MacOS/SlowQuitApps"
lipo -info "$LAUNCHER/Contents/MacOS/SlowQuitAppsLauncher"

echo "==> Installing to $BUILD"
mkdir -p "$BUILD"
rm -rf "${BUILD:?}/SlowQuitApps.app"
ditto "$APP" "$BUILD/SlowQuitApps.app"
xattr -cr "$BUILD/SlowQuitApps.app" 2>/dev/null || true

echo
echo "Build succeeded: $BUILD/SlowQuitApps.app"
echo "Run: open \"$BUILD/SlowQuitApps.app\""