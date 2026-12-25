#!/usr/bin/env bash
# Install Blood 0.0.22 (compatible with blood-aws v0.2.0).
set -euo pipefail
VERSION="${BLOOD_VERSION:-0.0.22}"
curl -fsSLO "https://github.com/anomalyco/blood/raw/v${VERSION}/tools/install/install.sh"
sh install.sh --version "$VERSION"
export PATH="${HOME}/.blood/bin:${PATH}"
blood --version
