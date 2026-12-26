#!/usr/bin/env bash
# Download Sphygmomanometer.app from the latest successful CI run and replace the local copy.
set -euo pipefail
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
ORIG_PWD=$PWD
APP_NAME=Sphygmomanometer.app
ARTIFACT=Sphygmomanometer-app

usage() {
  cat <<'EOF'
Usage: ./scripts/fetch-ci-app.sh [destination.app]

Finds the latest successful CI run, downloads the Sphygmomanometer-app
artifact, and replaces the local app.

Destination, in order:
  the argument, $SPHYGMO_APP, an existing copy in /Applications,
  ~/Applications, ~/Desktop, or ~/Downloads, else ~/Applications/Sphygmomanometer.app

BRANCH=name limits the search to that branch. Needs the GitHub CLI (`gh`) logged in.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

if ! command -v gh >/dev/null; then
  echo "fetch-ci-app: GitHub CLI (gh) is required" >&2
  exit 1
fi

abs_path() {
  local path=$1
  case "$path" in
    /*) printf '%s\n' "$path" ;;
    *) printf '%s\n' "$ORIG_PWD/$path" ;;
  esac
}

pick_dest() {
  if [[ -n "${1:-}" ]]; then
    abs_path "$1"
    return
  fi
  if [[ -n "${SPHYGMO_APP:-}" ]]; then
    abs_path "$SPHYGMO_APP"
    return
  fi
  local candidate
  for candidate in \
    "/Applications/$APP_NAME" \
    "$HOME/Applications/$APP_NAME" \
    "$HOME/Desktop/$APP_NAME" \
    "$HOME/Downloads/$APP_NAME"
  do
    if [[ -d "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done
  printf '%s\n' "$HOME/Applications/$APP_NAME"
}

DEST=$(pick_dest "${1:-}")
case "$DEST" in
  *.app) ;;
  *)
    echo "fetch-ci-app: destination must be a .app path, got $DEST" >&2
    exit 1
    ;;
esac

cd "$ROOT"
RUN_ARGS=(--workflow CI --status success --limit 1 --json databaseId,headBranch,headSha,url,createdAt)
if [[ -n "${BRANCH:-}" ]]; then
  RUN_ARGS+=(--branch "$BRANCH")
fi
RUN_LINE=$(gh run list "${RUN_ARGS[@]}" --jq '.[0] | [.databaseId, .headBranch, .headSha, .url] | @tsv')
IFS=$'\t' read -r RUN_ID RUN_BRANCH RUN_SHA RUN_URL <<<"$RUN_LINE"
if [[ -z "${RUN_ID:-}" || "$RUN_ID" == null ]]; then
  echo "fetch-ci-app: no successful CI run found" >&2
  exit 1
fi

WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/sphygmo-ci-app.XXXXXX")
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

gh run download "$RUN_ID" -n "$ARTIFACT" -D "$WORKDIR/artifact"
ZIP="$WORKDIR/artifact/Sphygmomanometer.app.zip"
if [[ ! -f "$ZIP" ]]; then
  echo "fetch-ci-app: artifact $ARTIFACT has no Sphygmomanometer.app.zip" >&2
  exit 1
fi

mkdir -p "$WORKDIR/extract"
if command -v ditto >/dev/null; then
  ditto -x -k "$ZIP" "$WORKDIR/extract"
else
  unzip -q "$ZIP" -d "$WORKDIR/extract"
fi
SRC="$WORKDIR/extract/$APP_NAME"
if [[ ! -d "$SRC/Contents/MacOS" ]]; then
  echo "fetch-ci-app: zip did not contain $APP_NAME" >&2
  exit 1
fi

if [[ "$(uname -s)" == Darwin ]] && pgrep -xq Sphygmomanometer; then
  osascript -e 'quit app "Sphygmomanometer"' >/dev/null || true
  sleep 1
fi

mkdir -p "$(dirname -- "$DEST")"
rm -rf "$DEST"
if command -v ditto >/dev/null; then
  ditto "$SRC" "$DEST"
else
  mv "$SRC" "$DEST"
fi
if command -v xattr >/dev/null; then
  xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
fi

echo "fetch-ci-app: run $RUN_ID ($RUN_BRANCH ${RUN_SHA:0:7})"
echo "fetch-ci-app: $RUN_URL"
echo "fetch-ci-app: replaced $DEST"
