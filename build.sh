#!/bin/bash
# Builds build/ClaudeBar.app (universal: Apple Silicon + Intel). Needs only the Xcode Command Line Tools.
#   ./build.sh            universal build
#   ./build.sh --native   faster, this Mac's architecture only
set -euo pipefail
cd "$(dirname "$0")"
APP=build/ClaudeBar.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/scripts" && cp scripts/hook.sh scripts/statusline.sh "$APP/Contents/Resources/scripts/"
SOURCES=$(find Sources -name '*.swift' | sort)
FRAMEWORKS="-framework AppKit -framework CoreAudio -framework AudioToolbox -framework IOKit -framework CoreWLAN -framework EventKit"
ARCHS="arm64 x86_64"
[ "${1:-}" = "--native" ] && ARCHS="$(uname -m)"
BINS=()
for arch in $ARCHS; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos12.0" $FRAMEWORKS $SOURCES -o "build/obj/ClaudeBar-$arch"
  BINS+=("build/obj/ClaudeBar-$arch")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/ClaudeBar"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP ($ARCHS)"
