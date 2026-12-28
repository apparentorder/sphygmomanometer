#!/usr/bin/env bash
# Linux backend gate: blood check, blood test, emit header, validate binding.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

# CRT must be installed for aws.crt (cdylib link). Reuse the install when present.
"$ROOT/scripts/ensure-crt.sh"

# The Blood UI fetches ui and hemocharts from the workspace lock.
(cd "$ROOT" && blood pkg fetch)

cd "$ROOT/backend"
blood check
blood test

OUT=${RUNNER_TEMP:-/tmp}/sphygmo-build
mkdir -p "$OUT"
blood build sphygmomanometer.c_api.c_entry --emit cdylib --emit-header "$OUT/sphygmo.h" -o "$OUT/libsphygmo.so"
"$ROOT/scripts/validate-binding.sh" "$ROOT/backend/schema.binding" "$OUT/sphygmo.h"

cd "$ROOT/app"
blood check
blood test
blood build sphygmo.main -o "$OUT/sphygmo"
echo "linux-backend: ok"
