#!/usr/bin/env bash
# Install the AWS CRT archives into backend/aws_crt/vendor, reusing a previous
# install or the CI cache. v0.7.0 publishes a prebuilt archive; a platform with
# no archive is built from the pinned blood-aws tag. Set SPHYGMO_CRT_FORCE=1 to
# install again. Cache directory: $SPHYGMO_CRT_CACHE (default ~/.cache/sphygmo-crt).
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
  line=$(grep "^${key}=" "$ROOT/scripts/crt-pin" || true)
  if [ -z "$line" ]; then
    return 1
  fi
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

file_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print tolower($1)}'
  else
    shasum -a 256 "$1" | awk '{print tolower($1)}'
  fi
}

archive_platform() {
  case "$(uname -sm)" in
    "Linux x86_64") printf '%s\n' "linux-x86_64" ;;
    "Linux aarch64"|"Linux arm64") printf '%s\n' "linux-arm64" ;;
    "Darwin arm64") printf '%s\n' "macos-arm64" ;;
    *) return 1 ;;
  esac
}

version_at_least() {
  python3 - "$1" "$2" <<'PY'
import sys
def parts(text):
    out = []
    for bit in text.split("."):
        digits = "".join(ch for ch in bit if ch.isdigit())
        out.append(int(digits or "0"))
    return out
have, need = parts(sys.argv[1]), parts(sys.argv[2])
n = max(len(have), len(need))
have += [0] * (n - len(have))
need += [0] * (n - len(need))
sys.exit(0 if have >= need else 1)
PY
}

# Returns 0 when the prebuilt archive was installed, 1 when this machine should
# build from source. A checksum mismatch stops the script.
install_prebuilt() {
  local platform expected name url work archive root manifest floor host
  platform=$(archive_platform) || return 1
  expected=$(pin_value "sha256-${platform}") || return 1
  if [ "$(uname -s)" = Linux ]; then
    host=$(getconf GNU_LIBC_VERSION 2>/dev/null | sed -n 's/^glibc //p')
    [ -n "$host" ] || return 1
  fi
  name="blood-aws-crt-${REF}-${platform}.tar.gz"
  url="https://github.com/guizmaii-opensource/blood-aws/releases/download/${REF}/${name}"
  work=$(mktemp -d "${TMPDIR:-/tmp}/sphygmo-crt.XXXXXX")
  archive="$work/$name"
  echo "ensure-crt: fetching prebuilt CRT $name"
  if ! curl -fsSL -o "$archive" "$url"; then
    rm -rf "$work"
    echo "ensure-crt: prebuilt CRT download failed" >&2
    return 1
  fi
  actual=$(file_sha256 "$archive")
  if [ "$actual" != "$expected" ]; then
    rm -rf "$work"
    echo "ensure-crt: $name SHA-256 $actual does not match the pinned $expected" >&2
    exit 1
  fi
  root="$work/unpack"
  mkdir -p "$root"
  python3 - "$archive" "$root" "blood-aws-crt-${REF}-${platform}" <<'PY'
import os, sys, tarfile
archive, dest, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
with tarfile.open(archive, "r:gz") as tf:
    members = tf.getmembers()
    if len(members) > 2000:
        raise SystemExit("ensure-crt: archive has too many files")
    total = 0
    for member in members:
        name = member.name
        if name != prefix and not name.startswith(prefix + "/"):
            raise SystemExit(f"ensure-crt: unexpected archive path {name}")
        rel = name[len(prefix):].lstrip("/")
        if rel.startswith("/") or ".." in rel.split("/"):
            raise SystemExit(f"ensure-crt: unsafe archive path {name}")
        if member.isdir():
            os.makedirs(os.path.join(dest, rel), exist_ok=True)
            continue
        if not member.isreg():
            raise SystemExit(f"ensure-crt: archive entry is not a plain file: {name}")
        total += member.size
        if total > 200 * 1024 * 1024:
            raise SystemExit("ensure-crt: archive is larger than 200 MiB unpacked")
        target = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        src = tf.extractfile(member)
        if src is None:
            raise SystemExit(f"ensure-crt: cannot read {name}")
        with open(target, "wb") as out:
            out.write(src.read())
PY
  manifest="$root/MANIFEST.txt"
  [ -f "$manifest" ] || { rm -rf "$work"; echo "ensure-crt: archive has no MANIFEST.txt" >&2; exit 1; }
  grep -qx "version: ${REF}" "$manifest" || { rm -rf "$work"; echo "ensure-crt: archive version is not ${REF}" >&2; exit 1; }
  grep -qx "platform: ${platform}" "$manifest" || { rm -rf "$work"; echo "ensure-crt: archive platform is not ${platform}" >&2; exit 1; }
  if [ "$(uname -s)" = Linux ]; then
    floor=$(sed -n 's/^glibc-min: //p' "$manifest")
    if [ -z "$floor" ] || ! version_at_least "$host" "$floor"; then
      rm -rf "$work"
      echo "ensure-crt: prebuilt CRT needs a newer glibc than this machine has"
      return 1
    fi
  elif [ "$(uname -s)" = Darwin ]; then
    floor=$(sed -n 's/^macos-min: //p' "$manifest")
    host=$(sw_vers -productVersion)
    if [ -z "$floor" ] || ! version_at_least "$host" "$floor"; then
      rm -rf "$work"
      echo "ensure-crt: prebuilt CRT needs a newer macOS than this machine has"
      return 1
    fi
  fi
  have_libs "$root/include" "$root/lib" || { rm -rf "$work"; echo "ensure-crt: archive is missing CRT libraries" >&2; exit 1; }
  mkdir -p "$VENDOR"
  install_from "$root/include" "$root/lib"
  rm -rf "$work"
  save_cache
  echo "ensure-crt: installed prebuilt CRT ($ID)"
}

if [ "${SPHYGMO_CRT_FORCE:-}" != 1 ] && have_install; then
  current=$(cat "$STAMP" 2>/dev/null || true)
  if [ "$current" = "$ID" ]; then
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

# Older installs landed in /usr/local. Copy them into the package only when the
# stamp names this pin.
if [ "${SPHYGMO_CRT_FORCE:-}" != 1 ] && have_libs /usr/local/include/blood-aws-crt /usr/local/lib/blood-aws-crt; then
  system_id=$(cat /usr/local/lib/blood-aws-crt/.sphygmo-crt-id 2>/dev/null || true)
  if [ "$system_id" = "$ID" ]; then
    echo "ensure-crt: copying existing CRT into $VENDOR"
    install_from /usr/local/include/blood-aws-crt /usr/local/lib/blood-aws-crt
    save_cache
    exit 0
  fi
fi

if install_prebuilt; then
  exit 0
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
