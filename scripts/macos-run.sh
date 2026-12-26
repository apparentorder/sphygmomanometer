#!/usr/bin/env bash
# Build the Blood CloudWatch library and launch the SwiftUI app against live AWS.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

"$ROOT/scripts/ensure-crt.sh"

mkdir -p "$ROOT/macos/.build"
cd "$ROOT/backend"
blood build sphygmomanometer.c_api.c_entry \
  --target arm64-apple-macos15.0 \
  --emit cdylib \
  --emit-header "$ROOT/macos/.build/sphygmo.h" \
  -o "$ROOT/macos/.build/libsphygmo.dylib"

export SPHYGMO_LIB="$ROOT/macos/.build/libsphygmo.dylib"
cd "$ROOT/macos"
exec swift run Sphygmomanometer
