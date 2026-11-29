#!/usr/bin/env bash
# Tests that the "Fetch plugin-ci scripts" step is byte-identical in every workflow that has it.
# Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# step_bodies FILE OUTPREFIX: write each "Fetch plugin-ci scripts" step (from its "- name:" line to
# the line before the next step or job) to OUTPREFIX.1, OUTPREFIX.2, ...
step_bodies() {
  awk -v prefix="$2" '
    /^      - name: Fetch plugin-ci scripts$/ { n++; out = prefix "." n; inside = 1 }
    inside && n > 0 && !/^      - name: Fetch plugin-ci scripts$/ && (/^      - / || /^  [A-Za-z_-]+:/ || /^[A-Za-z_-]+:/) { inside = 0 }
    inside { print > out }
  ' "$1"
}

mkdir -p "$TMP/steps"
count=0
for f in .github/workflows/check.yml .github/workflows/badges.yml .github/workflows/release.yml; do
  step_bodies "$f" "$TMP/steps/$(basename "$f")"
done
for s in "$TMP"/steps/*.*.[0-9]*; do
  [ -f "$s" ] && count=$((count + 1))
done
check "three Fetch plugin-ci scripts steps" 3 "$count"

first=""
for s in "$TMP"/steps/*.*.[0-9]*; do
  [ -f "$s" ] || continue
  if [ -z "$first" ]; then first="$s"; continue; fi
  check "$(basename "$s") matches $(basename "$first")" "$(cat "$first")" "$(cat "$s")"
done
# A step body must hold the fetch itself, not be empty.
check "step body has the fetch command" 1 "$(grep -c 'fetch -q --depth 1' "$first")"

finish
