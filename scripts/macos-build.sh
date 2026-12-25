#!/usr/bin/env bash
# macOS arm64 build: CRT, Blood cdylib + header, Swift package generate, swift test, .app bundle.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"
OUT=${RUNNER_TEMP:-/tmp}/sphygmo-macos
mkdir -p "$OUT"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

# Reuse an existing CRT install or the CI cache. Protocol sources stay vendored.
"$ROOT/scripts/ensure-crt.sh"

cd "$ROOT/backend"
blood check
blood test

# Blood refuses staticlib when a dep carries -l/-L flags (aws.crt). Use cdylib for the FFI slice.
blood build sphygmomanometer.c_api.c_entry \
  --target arm64-apple-macos15.0 \
  --emit cdylib \
  --emit-header "$OUT/sphygmo.h" \
  -o "$OUT/libsphygmo.dylib"

"$ROOT/scripts/validate-binding.sh" "$ROOT/backend/schema.binding" "$OUT/sphygmo.h"

# Swift tests stay mock-backed. The packaged app loads libsphygmo for live CloudWatch.
cd "$ROOT/macos"
swift build
SNAPSHOT_DIR="$OUT/snapshots" swift test
mkdir -p "$OUT/snapshots"

# Package a minimal .app that launches the SwiftPM executable.
APP="$OUT/Sphygmomanometer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN=$(swift build --show-bin-path)/Sphygmomanometer
cp "$BIN" "$APP/Contents/MacOS/Sphygmomanometer"
cp "$OUT/libsphygmo.dylib" "$APP/Contents/MacOS/libsphygmo.dylib"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>Sphygmomanometer</string>
  <key>CFBundleIdentifier</key>
  <string>app.sphygmomanometer.poc</string>
  <key>CFBundleName</key>
  <string>Sphygmomanometer</string>
  <key>CFBundleDisplayName</key>
  <string>Sphygmomanometer</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
  <key>CFBundleVersion</key>
  <string>0.1.0</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
</dict>
</plist>
PLIST

# Keep Blood artifacts next to the app for local FFI wiring.
cp "$OUT/libsphygmo.dylib" "$OUT/sphygmo.h" "$APP/Contents/Resources/" 2>/dev/null || true
cp -R "$OUT/snapshots" "$OUT/ui-snapshots" 2>/dev/null || true

echo "macos-build: app at $APP"
echo "macos-build: snapshots under $OUT/snapshots"
