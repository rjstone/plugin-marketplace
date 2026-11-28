#!/usr/bin/env bash
# Release guard: the pushed tag must match the version in the plugin manifest.
# Usage: version-guard.sh TAG MANIFEST
set -euo pipefail

tag="${1:?usage: version-guard.sh TAG MANIFEST}"
manifest="${2:?usage: version-guard.sh TAG MANIFEST}"

if [ ! -f "$manifest" ]; then
  echo "::error::no plugin manifest at $manifest"
  exit 1
fi

version="$(jq -r '.version // empty' "$manifest")"
if [ -z "$version" ]; then
  echo "::error::no version in $manifest"
  exit 1
fi

if [ "${tag#v}" != "$version" ]; then
  echo "::error::tag $tag does not match version $version in $manifest"
  exit 1
fi
echo "tag $tag matches version $version"
