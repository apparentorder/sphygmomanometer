#!/usr/bin/env bash
# Build the Blood CloudWatch window and launch it. Pass --mock for the fixture client.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

"$ROOT/scripts/ensure-crt.sh"
(cd "$ROOT" && blood pkg fetch)

mkdir -p "$ROOT/macos/.build"
cd "$ROOT/app"
blood build sphygmo.main --target arm64-apple-macos15.0 -o "$ROOT/macos/.build/sphygmo"
exec "$ROOT/macos/.build/sphygmo" "$@"
