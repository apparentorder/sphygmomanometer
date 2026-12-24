#!/usr/bin/env bash
# Validate schema.binding symbols against an emitted C header.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
SCHEMA=${1:-"$ROOT/backend/schema.binding"}
HEADER=${2:-}

if [ -z "$HEADER" ]; then
  echo "usage: validate-binding.sh SCHEMA HEADER" >&2
  exit 2
fi

python3 - "$SCHEMA" "$HEADER" <<'PY'
import re, sys
schema_path, header_path = sys.argv[1], sys.argv[2]
schema = open(schema_path).read()
header = open(header_path).read()

symbols = []
prefix = None
for line in schema.splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    if line.startswith("symbols "):
        prefix = line.split()[1]
    m = re.match(r"fn\s+\w+.*\sas\s+(\w+)\s*$", line)
    if m:
        symbols.append(m.group(1))

if not symbols:
    sys.exit("no fn symbols found in schema")
if not prefix:
    sys.exit("no symbols prefix in schema")

missing = []
for sym in symbols:
    if not sym.startswith(prefix.rstrip("_")) and not sym.startswith(prefix):
        missing.append(f"prefix mismatch: {sym}")
    if f" {sym}(" not in header and f"*{sym}(" not in header:
        # match extern declarations
        if not re.search(rf"\b{re.escape(sym)}\s*\(", header):
            missing.append(sym)

runtime = [
    "blood_thread_enter",
    "blood_thread_leave",
    "blood_last_trap_code",
    "blood_last_trap_msg",
    "blood_cdylib_last_trap",
]
for sym in runtime:
    if not re.search(rf"\b{re.escape(sym)}\s*\(", header):
        missing.append(sym)

if missing:
    print("binding/header mismatch:")
    for m in missing:
        print(" -", m)
    sys.exit(1)

print(f"ok: {len(symbols)} schema symbols and {len(runtime)} runtime decls match {header_path}")
PY
