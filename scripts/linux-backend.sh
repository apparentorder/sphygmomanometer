#!/usr/bin/env bash
# Linux backend gate: blood check, blood test, emit header, validate binding.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
export PATH="${HOME}/.blood/bin:${PATH}"

if ! command -v blood >/dev/null; then
  "$ROOT/scripts/install-blood.sh"
  export PATH="${HOME}/.blood/bin:${PATH}"
fi

# CRT must be installed for aws.crt (cdylib link).
if [ ! -f /usr/local/lib/blood-aws-crt/libaws-c-auth.a ]; then
  echo "CRT missing under /usr/local/lib/blood-aws-crt" >&2
  echo "Clone blood-aws v0.1.0, run scripts/build-crt.sh && sudo scripts/install-crt.sh" >&2
  exit 1
fi

cd "$ROOT/backend"
blood pkg fetch
blood check
blood test

OUT=${RUNNER_TEMP:-/tmp}/sphygmo-build
mkdir -p "$OUT"
blood build sphygmomanometer.c_api.c_entry --emit cdylib --emit-header "$OUT/sphygmo.h" -o "$OUT/libsphygmo.so"
"$ROOT/scripts/validate-binding.sh" "$ROOT/backend/schema.binding" "$OUT/sphygmo.h"
echo "linux-backend: ok"
