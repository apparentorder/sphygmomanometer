#!/usr/bin/env bash
# Install the AWS CRT archives blood-aws builds, reusing a previous install or CI cache.
# Set SPHYGMO_CRT_FORCE=1 to rebuild. Cache directory: $SPHYGMO_CRT_CACHE
# (default ~/.cache/sphygmo-crt).
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
CACHE=${SPHYGMO_CRT_CACHE:-$HOME/.cache/sphygmo-crt}
INCLUDE=/usr/local/include/blood-aws-crt
LIB=/usr/local/lib/blood-aws-crt
STAMP=$LIB/.sphygmo-crt-id

pin_value() {
  local key=$1
  local line
  line=$(grep "^${key}=" "$ROOT/scripts/crt-pin")
  printf '%s\n' "${line#*=}"
}

case "$(uname -s)" in
  Darwin) REF=${BLOOD_AWS_REF:-$(pin_value macos)} ;;
  *) REF=${BLOOD_AWS_REF:-$(pin_value linux)} ;;
esac
ID="blood-aws-crt ${REF} $(uname -s) $(uname -m)"

have_install() {
  [ -f "$LIB/libaws-c-auth.a" ] && [ -f "$LIB/libcrypto.a" ] && [ -f "$LIB/libs2n.a" ] && [ -d "$INCLUDE/aws" ]
}

cache_matches() {
  [ -f "$CACHE/lib/libaws-c-auth.a" ] && [ -f "$CACHE/lib/libcrypto.a" ] && [ "$(cat "$CACHE/id" 2>/dev/null)" = "$ID" ]
}

install_from() {
  local src_include=$1 src_lib=$2
  sudo rm -rf "$INCLUDE" "$LIB"
  sudo mkdir -p "$INCLUDE" "$LIB"
  sudo cp -R "$src_include/." "$INCLUDE/"
  sudo cp "$src_lib"/*.a "$LIB/"
  printf '%s\n' "$ID" | sudo tee "$STAMP" >/dev/null
}

save_cache() {
  rm -rf "$CACHE"
  mkdir -p "$CACHE/include" "$CACHE/lib"
  cp -R "$INCLUDE/." "$CACHE/include/"
  cp "$LIB"/*.a "$CACHE/lib/"
  printf '%s\n' "$ID" >"$CACHE/id"
}

if [ "${SPHYGMO_CRT_FORCE:-}" != 1 ] && have_install; then
  current=$(cat "$STAMP" 2>/dev/null || true)
  if [ -z "$current" ] || [ "$current" = "$ID" ]; then
    if [ -z "$current" ]; then
      printf '%s\n' "$ID" | sudo tee "$STAMP" >/dev/null
    fi
    if ! cache_matches; then
      save_cache
    fi
    echo "ensure-crt: already installed ($ID)"
    exit 0
  fi
fi

if [ "${SPHYGMO_CRT_FORCE:-}" != 1 ] && cache_matches; then
  echo "ensure-crt: restoring cached CRT ($ID)"
  install_from "$CACHE/include" "$CACHE/lib"
  exit 0
fi

echo "ensure-crt: building CRT from blood-aws $REF"
SRC=${SPHYGMO_BLOOD_AWS_SRC:-${RUNNER_TEMP:-/tmp}/sphygmo-blood-aws}
rm -rf "$SRC"
git init -q "$SRC"
git -C "$SRC" remote add origin https://github.com/guizmaii-opensource/blood-aws.git
git -C "$SRC" fetch -q --depth 1 origin "$REF"
git -C "$SRC" checkout -q --force FETCH_HEAD
(cd "$SRC" && scripts/build-crt.sh && sudo scripts/install-crt.sh)
printf '%s\n' "$ID" | sudo tee "$STAMP" >/dev/null
save_cache
echo "ensure-crt: installed ($ID)"
