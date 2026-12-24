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

# blood-aws v0.1.0 CRT package is Linux-oriented; for macOS linking use main's CRT build
# while keeping the project's locked aws runtime at v0.1.0 for protocol compatibility.
BLOOD_AWS_REF=${BLOOD_AWS_REF:-main}
if [ ! -d "$OUT/blood-aws" ]; then
  git clone --depth 1 --branch "$BLOOD_AWS_REF" https://github.com/guizmaii-opensource/blood-aws.git "$OUT/blood-aws"
fi
(cd "$OUT/blood-aws" && scripts/build-crt.sh && sudo scripts/install-crt.sh)

cd "$ROOT/backend"
blood pkg fetch

# If the locked aws.crt lacks a macos Link stanza, overlay main's package.blood for the fetch cache.
CRT_PKG=$(find "$ROOT/backend/.blood" -path '*/aws/crt/package.blood' 2>/dev/null | head -1 || true)
if [ -n "$CRT_PKG" ] && ! grep -q 'macos:' "$CRT_PKG"; then
  echo "overlaying macos Link stanza onto fetched aws.crt package.blood"
  cp "$OUT/blood-aws/aws/crt/package.blood" "$CRT_PKG"
fi

blood check
blood test

# Blood refuses staticlib when a dep carries -l/-L flags (aws.crt). Use cdylib for the FFI slice.
blood build sphygmomanometer.c_api.c_entry \
  --target arm64-apple-macos15.0 \
  --emit cdylib \
  --emit-header "$OUT/sphygmo.h" \
  -o "$OUT/libsphygmo.dylib"

"$ROOT/scripts/validate-binding.sh" "$ROOT/backend/schema.binding" "$OUT/sphygmo.h"

# SwiftUI app / tests are mockable and do not require the Blood dylib for CI snapshots.
cd "$ROOT/macos"
swift build
SNAPSHOT_DIR="$OUT/snapshots" swift test
mkdir -p "$OUT/snapshots"

# Package a minimal .app that launches the SwiftPM executable (mock-backed in CI).
APP="$OUT/Sphygmomanometer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
BIN=$(swift build --show-bin-path)/Sphygmomanometer
cp "$BIN" "$APP/Contents/MacOS/Sphygmomanometer"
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
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0</string>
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
