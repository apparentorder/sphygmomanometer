#!/usr/bin/env bash
# Install Blood 0.0.22 (compatible with blood-aws v0.2.0).
# Downloads the release archive, verifies SHA-256 against a pinned digest, then
# installs via the upstream installer (which also checks SHA256SUMS.txt).
set -euo pipefail

VERSION="${BLOOD_VERSION:-0.0.22}"
REPO="${BLOOD_TOOLCHAIN_REPO:-anomalyco/blood}"
ROOT="${BLOOD_HOME:-${HOME}/.blood}"
WORKDIR=$(mktemp -d "${TMPDIR:-/tmp}/blood-install.XXXXXX")
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

host_triple() {
  case "$(uname -sm)" in
    "Darwin arm64") printf '%s\n' "macos-arm64" ;;
    "Linux x86_64") printf '%s\n' "linux-x86_64" ;;
    "Linux aarch64") printf '%s\n' "linux-arm64" ;;
    *)
      echo "install-blood: unsupported platform $(uname -sm)" >&2
      exit 1
      ;;
  esac
}

expected_sha256() {
  case "$1" in
    linux-arm64) printf '%s\n' "2a40114ff137097ea3910351f8859762712af567d5d4387ccf92ed15071da468" ;;
    linux-x86_64) printf '%s\n' "f2189452575967f00d754e8a9c67dc6a915f9d8e8110b65514dcf52547e20b7b" ;;
    macos-arm64) printf '%s\n' "c25990eff1787df0a1be04a66173f5f46c32d0c9c90766ec3b28a70d6f17d5c4" ;;
    *)
      echo "install-blood: no pinned SHA-256 for $1" >&2
      exit 1
      ;;
  esac
}

file_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print tolower($1)}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print tolower($1)}'
  else
    echo "install-blood: neither sha256sum nor shasum is available" >&2
    exit 1
  fi
}

TRIPLE=$(host_triple)
ARCHIVE_NAME="blood-${VERSION}-${TRIPLE}.tar.gz"
EXPECTED=$(expected_sha256 "$TRIPLE")
BASE_URL="https://github.com/${REPO}/releases/download/v${VERSION}"

curl -fsSL "${BASE_URL}/${ARCHIVE_NAME}" -o "${WORKDIR}/${ARCHIVE_NAME}"
curl -fsSL "${BASE_URL}/SHA256SUMS.txt" -o "${WORKDIR}/SHA256SUMS.txt"
curl -fsSL "https://github.com/${REPO}/raw/v${VERSION}/tools/install/install.sh" -o "${WORKDIR}/install.sh"

ACTUAL=$(file_sha256 "${WORKDIR}/${ARCHIVE_NAME}")
if [ "$ACTUAL" != "$EXPECTED" ]; then
  echo "install-blood: SHA-256 mismatch for ${ARCHIVE_NAME}" >&2
  echo "  expected: ${EXPECTED}" >&2
  echo "  actual:   ${ACTUAL}" >&2
  exit 1
fi

# Fail closed if SHA256SUMS.txt disagrees with the pin (upstream or mirror tampering).
if ! grep -F "$EXPECTED" "${WORKDIR}/SHA256SUMS.txt" | grep -F "$ARCHIVE_NAME" >/dev/null; then
  echo "install-blood: ${ARCHIVE_NAME} pin missing from SHA256SUMS.txt" >&2
  exit 1
fi

sh "${WORKDIR}/install.sh" \
  --version "$VERSION" \
  --repo "$REPO" \
  --root "$ROOT" \
  --archive "${WORKDIR}/${ARCHIVE_NAME}" \
  --checksums "${WORKDIR}/SHA256SUMS.txt"

export PATH="${ROOT}/bin:${PATH}"
blood --version
