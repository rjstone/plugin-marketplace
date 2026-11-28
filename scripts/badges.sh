#!/usr/bin/env bash
# Render README badges as SVG files, offline, with shields.io's own renderer (badge-maker).
#
#   bash scripts/badges.sh SPEC OUTDIR
#
# SPEC has one badge per line: name|label|message|color (color: a badge-maker name such as
# brightgreen, red, blue, lightgrey, or #rgb / #rrggbb). Each becomes OUTDIR/<name>.svg.
# Empty lines and lines starting with # are skipped. Lives in plugin-ci and is run by check.yml's
# "render-badges" job, which builds SPEC with badge-spec.sh; the "push-badges" job then pushes
# OUTDIR to the orphan branch "badges".
#
# badge-maker and every package it depends on are locked, with integrity hashes, in
# badges/package-lock.json next to this script (the pin is in badges/package.json). The script
# installs them with "npm ci --ignore-scripts" into badges/node_modules and runs the installed
# "badge" command; it refuses to run without the lockfile.
#
# Environment:
#   BADGE_COMMAND  optional: a command to run instead of the locked badge-maker, with the same
#                  arguments (LABEL MESSAGE :COLOR, SVG on stdout). Only the tests set it, to a
#                  stub, so they need no network. Unset or empty = install from the lockfile.
set -euo pipefail

spec=${1:?usage: badges.sh SPEC OUTDIR}
out=${2:?usage: badges.sh SPEC OUTDIR}

badge=${BADGE_COMMAND:-}
if [ -z "$badge" ]; then
  project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/badges"
  if [ ! -f "$project/package.json" ] || [ ! -f "$project/package-lock.json" ]; then
    echo "badges.sh: missing $project/package.json or package-lock.json: badge-maker must be installed from the lockfile" >&2
    exit 1
  fi
  (cd "$project" && npm ci --ignore-scripts --no-audit --no-fund) >&2
  badge="$project/node_modules/.bin/badge"
fi

mkdir -p "$out"

while IFS='|' read -r name label message color || [ -n "${name:-}" ]; do
  case "$name" in ''|'#'*) continue ;; esac
  if ! [[ "$name" =~ ^[a-z0-9-]+$ ]]; then
    echo "badges.sh: bad badge name: $name" >&2
    exit 1
  fi
  "$badge" "$label" "$message" ":$color" > "$out/$name.svg"
  echo "wrote $out/$name.svg ($label: $message)"
done < "$spec"
