#!/usr/bin/env bash
# macOS arm64 build: CRT, Blood UI app, and the Swift tests that still cover the old window.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"
OUT=${RUNNER_TEMP:-/tmp}/sphygmo-macos
mkdir -p "$OUT"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

# Reuse an existing CRT install or the local cache. Protocol sources stay vendored.
"$ROOT/scripts/ensure-crt.sh"

# The Blood UI fetches ui and hemocharts from the workspace lock.
(cd "$ROOT" && blood pkg fetch)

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

# Finder-launched apps resolve deps relative to the executable (@loader_path).
if command -v install_name_tool >/dev/null; then
  install_name_tool -id "@loader_path/libsphygmo.dylib" "$OUT/libsphygmo.dylib"
fi

# Swift tests stay mock-backed by default; live FFI contract tests load libsphygmo via SPHYGMO_LIB.
cd "$ROOT/macos"
export SPHYGMO_LIB="$OUT/libsphygmo.dylib"
STAMP_SRC="$ROOT/macos/Sources/SphygmomanometerApp/BuildStamp.swift"
BUILT_AT=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
# Pull-request CI checks out the merge commit. Stamp the branch head when CI provides it.
if [[ -n "${SPHYGMO_COMMIT:-}" ]]; then
  COMMIT=${SPHYGMO_COMMIT:0:7}
else
  COMMIT=$(git -C "$ROOT" rev-parse --short HEAD)
fi
STAMP_BACKUP=$(mktemp)
cp "$STAMP_SRC" "$STAMP_BACKUP"
restore_stamp() { cp "$STAMP_BACKUP" "$STAMP_SRC"; rm -f "$STAMP_BACKUP"; }
trap restore_stamp EXIT
python3 - "$STAMP_SRC" "$COMMIT" "$BUILT_AT" <<'PY'
import pathlib, re, sys
path = pathlib.Path(sys.argv[1])
commit, built = sys.argv[2], sys.argv[3]
if not re.fullmatch(r"[0-9a-f]+", commit):
    raise SystemExit(f"macos-build: unexpected commit id {commit!r}")
text = path.read_text()
text, commit_count = re.subn(r'static let commit = "[^"]*"', f'static let commit = "{commit}"', text, count=1)
text, built_count = re.subn(r'static let builtAt = "[^"]*"', f'static let builtAt = "{built}"', text, count=1)
if commit_count != 1 or built_count != 1:
    raise SystemExit("macos-build: BuildStamp.swift is missing commit or builtAt")
path.write_text(text)
PY
swift build
SNAPSHOT_DIR="$OUT/snapshots" SPHYGMO_LIB="$OUT/libsphygmo.dylib" swift test
mkdir -p "$OUT/snapshots"

# Package a minimal .app that launches the SwiftPM executable.
APP="$OUT/Sphygmomanometer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources"
BIN=$(swift build --show-bin-path)/Sphygmomanometer
cp "$BIN" "$APP/Contents/MacOS/Sphygmomanometer"
cp "$OUT/libsphygmo.dylib" "$APP/Contents/MacOS/libsphygmo.dylib"
cp "$OUT/libsphygmo.dylib" "$APP/Contents/Frameworks/libsphygmo.dylib"
chmod +x "$APP/Contents/MacOS/Sphygmomanometer" "$APP/Contents/MacOS/libsphygmo.dylib"
if command -v install_name_tool >/dev/null; then
  install_name_tool -id "@loader_path/libsphygmo.dylib" "$APP/Contents/MacOS/libsphygmo.dylib"
  install_name_tool -id "@loader_path/../Frameworks/libsphygmo.dylib" "$APP/Contents/Frameworks/libsphygmo.dylib" || true
fi
cat > "$APP/Contents/Info.plist" <<PLIST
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
  <string>0.4.0</string>
  <key>CFBundleVersion</key>
  <string>0.4.0</string>
  <key>SphygmoBuildCommit</key>
  <string>${COMMIT}</string>
  <key>SphygmoBuildTimestamp</key>
  <string>${BUILT_AT}</string>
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

# Ad-hoc sign so a downloaded app can load the bundled dylib, and zip with ditto
# so the .app bundle survives the CI artifact.
if command -v codesign >/dev/null; then
  codesign --force --sign - "$APP/Contents/MacOS/libsphygmo.dylib"
  codesign --force --sign - "$APP/Contents/Frameworks/libsphygmo.dylib"
  codesign --force --deep --sign - "$APP"
fi
ditto -c -k --keepParent "$APP" "$OUT/Sphygmomanometer-swift.app.zip"

# The downloadable Mac app is the Blood window.
cd "$ROOT/app"
blood check
blood test
blood build sphygmo.main --target arm64-apple-macos15.0 --release -o "$OUT/sphygmo"

APP="$OUT/Sphygmomanometer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fixtures"
cp "$OUT/sphygmo" "$APP/Contents/MacOS/Sphygmomanometer"
chmod +x "$APP/Contents/MacOS/Sphygmomanometer"
cp "$ROOT/macos/Sources/SphygmomanometerCore/Fixtures/"*.json "$APP/Contents/Resources/Fixtures/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>Sphygmomanometer</string>
  <key>CFBundleIdentifier</key>
  <string>app.sphygmomanometer.blood</string>
  <key>CFBundleName</key>
  <string>Sphygmomanometer</string>
  <key>CFBundleDisplayName</key>
  <string>Sphygmomanometer</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.4.0</string>
  <key>CFBundleVersion</key>
  <string>0.4.0</string>
  <key>SphygmoBuildCommit</key>
  <string>${COMMIT}</string>
  <key>SphygmoBuildTimestamp</key>
  <string>${BUILT_AT}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
</dict>
</plist>
PLIST
if command -v codesign >/dev/null; then
  codesign --force --deep --sign - "$APP"
fi
ditto -c -k --keepParent "$APP" "$OUT/Sphygmomanometer.app.zip"

echo "macos-build: app at $APP"
echo "macos-build: zip at $OUT/Sphygmomanometer.app.zip"
echo "macos-build: snapshots under $OUT/snapshots"
