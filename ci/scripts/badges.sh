#!/usr/bin/env bash
# Render README badges as SVG files, offline, with shields.io's own renderer (badge-maker).
#
#   bash scripts/badges.sh SPEC OUTDIR
#
# SPEC has one badge per line: name|label|message|color or name|label|message|color|logo (color:
# a badge-maker name such as brightgreen, red, blue, lightgrey, or #rgb / #rrggbb; logo: the
# name of a file badges/logos/<logo>.svg next to this script). Each becomes OUTDIR/<name>.svg.
# Empty lines and lines starting with # are skipped. Lives in the shared CI and is run by check.yml's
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

project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/badges"
stub=${BADGE_COMMAND:-}
badge=$stub
if [ -z "$badge" ]; then
  if [ ! -f "$project/package.json" ] || [ ! -f "$project/package-lock.json" ]; then
    echo "badges.sh: missing $project/package.json or package-lock.json: badge-maker must be installed from the lockfile" >&2
    exit 1
  fi
  (cd "$project" && npm ci --ignore-scripts --no-audit --no-fund) >&2
  badge="$project/node_modules/.bin/badge"
fi

mkdir -p "$out"

while IFS='|' read -r name label message color logo || [ -n "${name:-}" ]; do
  case "$name" in ''|'#'*) continue ;; esac
  if ! [[ "$name" =~ ^[a-z0-9-]+$ ]]; then
    echo "badges.sh: bad badge name: $name" >&2
    exit 1
  fi
  if [ -n "${logo:-}" ]; then
    if ! [[ "$logo" =~ ^[a-z0-9]+$ ]] || [ ! -f "$project/logos/$logo.svg" ]; then
      echo "badges.sh: unknown logo for badge $name: $logo" >&2
      exit 1
    fi
  fi
  if [ -n "${logo:-}" ] && [ -z "$stub" ]; then
    node "$project/render-logo.cjs" "$label" "$message" "$color" "$project/logos/$logo.svg" > "$out/$name.svg"
  else
    "$badge" "$label" "$message" ":$color" > "$out/$name.svg"
  fi
  echo "wrote $out/$name.svg ($label: $message)"
done < "$spec"
