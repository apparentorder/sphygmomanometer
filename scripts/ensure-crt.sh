#!/usr/bin/env bash
# Build the AWS CRT archives into backend/aws_crt/vendor, reusing a previous
# build or the CI cache. Set SPHYGMO_CRT_FORCE=1 to rebuild.
# Cache directory: $SPHYGMO_CRT_CACHE (default ~/.cache/sphygmo-crt).
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
CACHE=${SPHYGMO_CRT_CACHE:-$HOME/.cache/sphygmo-crt}
VENDOR=$ROOT/backend/aws_crt/vendor
INCLUDE=$VENDOR/include
LIB=$VENDOR/lib
STAMP=$VENDOR/.sphygmo-crt-id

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

have_libs() {
  local include=$1 lib=$2
  [ -f "$lib/libaws-c-auth.a" ] && [ -f "$lib/libcrypto.a" ] && [ -f "$lib/libs2n.a" ] && [ -d "$include/aws" ]
}

have_install() {
  have_libs "$INCLUDE" "$LIB"
}

cache_matches() {
  have_libs "$CACHE/include" "$CACHE/lib" && [ "$(cat "$CACHE/id" 2>/dev/null)" = "$ID" ]
}

install_from() {
  local src_include=$1 src_lib=$2
  rm -rf "$INCLUDE" "$LIB"
  mkdir -p "$INCLUDE" "$LIB"
  cp -R "$src_include/." "$INCLUDE/"
  cp "$src_lib"/*.a "$LIB/"
  printf '%s\n' "$ID" >"$STAMP"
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
      printf '%s\n' "$ID" >"$STAMP"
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

# Older installs landed in /usr/local. Copy them into the package if they match.
if [ "${SPHYGMO_CRT_FORCE:-}" != 1 ] && have_libs /usr/local/include/blood-aws-crt /usr/local/lib/blood-aws-crt; then
  system_id=$(cat /usr/local/lib/blood-aws-crt/.sphygmo-crt-id 2>/dev/null || true)
  if [ -z "$system_id" ] || [ "$system_id" = "$ID" ]; then
    echo "ensure-crt: copying existing CRT into $VENDOR"
    install_from /usr/local/include/blood-aws-crt /usr/local/lib/blood-aws-crt
    save_cache
    exit 0
  fi
fi

echo "ensure-crt: building CRT from blood-aws $REF"
SRC=${SPHYGMO_BLOOD_AWS_SRC:-${RUNNER_TEMP:-/tmp}/sphygmo-blood-aws}
rm -rf "$SRC"
git init -q "$SRC"
git -C "$SRC" remote add origin https://github.com/guizmaii-opensource/blood-aws.git
git -C "$SRC" fetch -q --depth 1 origin "$REF"
git -C "$SRC" checkout -q --force FETCH_HEAD
mkdir -p "$VENDOR"
(cd "$SRC" && CRT_PREFIX="$VENDOR" scripts/build-crt.sh)
printf '%s\n' "$ID" >"$STAMP"
save_cache
echo "ensure-crt: installed ($ID)"
