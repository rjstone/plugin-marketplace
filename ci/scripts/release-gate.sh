#!/usr/bin/env bash
# The release gate: runs the plugin repo's own scripts/ci.sh in its checkout (the release tree).
# CI_BASE_SHA and CI_BADGES are unset so ci.sh checks the whole repo and writes no badges.
# Usage: release-gate.sh
set -euo pipefail

if [ -f scripts/ci.sh ]; then
  env -u CI_BASE_SHA -u CI_BADGES bash scripts/ci.sh
else
  echo "::notice::no scripts/ci.sh in this repo: no release gate"
fi
