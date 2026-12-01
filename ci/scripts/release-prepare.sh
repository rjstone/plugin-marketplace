#!/usr/bin/env bash
# Makes the release commit of a manual release run, as a patch. Run in the plugin repo's checkout.
# It runs the repo's own scripts/release.sh VERSION (which sets the version, rebuilds generated
# files and regenerates the changelog), checks the result and writes the staged changes to PATCH.
# The job that holds the write token applies that patch; nothing is committed or pushed here.
# Usage: release-prepare.sh VERSION MANIFEST PATCH
set -euo pipefail

usage="usage: release-prepare.sh VERSION MANIFEST PATCH"
version="${1:?$usage}"
manifest="${2:?$usage}"
patch="${3:?$usage}"
changelog="${CHANGELOG:-CHANGELOG.md}"

if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::not a version (X.Y.Z): $version"
  exit 2
fi

die() {
  echo "::error::$1"
  exit 1
}

[ -f scripts/release.sh ] \
  || die "this repo has no scripts/release.sh; a manual release needs it (see the marketplace's ci/README.md)"

bash scripts/release.sh "$version" || die "scripts/release.sh $version failed"

[ "$(jq -r '.version // empty' "$manifest")" = "$version" ] \
  || die "scripts/release.sh did not set version $version in $manifest"
grep -qF "## [$version]" "$changelog" 2> /dev/null \
  || die "scripts/release.sh left $changelog without a section for $version"

git add -A
if git diff --cached --quiet; then
  die "scripts/release.sh changed nothing"
fi
# A release commit never touches workflows (the token that pushes it could not anyway).
if git diff --cached --name-only | grep -q '^\.github/'; then
  die "scripts/release.sh changed files under .github/"
fi

mkdir -p "$(dirname "$patch")"
git diff --cached --binary > "$patch"
echo "release commit for v$version:"
git diff --cached --stat
