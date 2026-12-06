#!/usr/bin/env bash
# Tests that the "Fetch shared CI scripts" step is byte-identical in every workflow that has it.
# Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# step_bodies FILE OUTPREFIX: write each "Fetch shared CI scripts" step (from its "- name:" line to
# the line before the next step or job) to OUTPREFIX.1, OUTPREFIX.2, ...
step_bodies() {
  awk -v prefix="$2" '
    /^      - name: Fetch shared CI scripts$/ { n++; out = prefix "." n; inside = 1 }
    inside && n > 0 && !/^      - name: Fetch shared CI scripts$/ && (/^      - / || /^  [A-Za-z_-]+:/ || /^[A-Za-z_-]+:/) { inside = 0 }
    inside { print > out }
  ' "$1"
}

mkdir -p "$TMP/steps"
count=0
for f in "$ROOT"/.github/workflows/plugin-check.yml "$ROOT"/.github/workflows/plugin-badges.yml "$ROOT"/.github/workflows/plugin-release.yml "$ROOT"/.github/workflows/plugin-npm-publish.yml "$ROOT"/.github/workflows/plugin-mcp-registry.yml; do
  step_bodies "$f" "$TMP/steps/$(basename "$f")"
done
for s in "$TMP"/steps/*.*.[0-9]*; do
  [ -f "$s" ] && count=$((count + 1))
done
check "seven Fetch shared CI scripts steps" 7 "$count"

first=""
for s in "$TMP"/steps/*.*.[0-9]*; do
  [ -f "$s" ] || continue
  if [ -z "$first" ]; then first="$s"; continue; fi
  check "$(basename "$s") matches $(basename "$first")" "$(cat "$first")" "$(cat "$s")"
done
# A step body must hold the fetch itself, not be empty.
check "step body has the fetch command" 1 "$(grep -c 'fetch -q --depth 1' "$first")"

# The registry workflow hands the server.json input to both validate and publish, not a fixed name.
mcp="$ROOT/.github/workflows/plugin-mcp-registry.yml"
# shellcheck disable=SC2016  # the single quotes are deliberate: the pattern holds a literal $SERVER_JSON
check 'registry publish passes "$SERVER_JSON" to both validate and publish' 2 \
  "$(grep -cE '\./mcp-publisher (validate|publish) "\$SERVER_JSON"' "$mcp" || true)"

# Every shared-workflow or validate-action reference in the plugin-*.yml files uses one
# repo and ref, and they equal the fallbacks of the "Fetch shared CI scripts" step.
wf="$ROOT/.github/workflows"
refs="$(grep -hoE 'uses: *[^ ]+/(\.github/workflows/plugin-[a-z-]+\.yml|ci/actions/validate)@[A-Za-z0-9_/-]+' "$wf"/plugin-*.yml \
  | sed -E 's/^uses: *//; s#/(\.github/workflows/|ci/actions/).*@# @#' | sort -u || true)"
check "shared uses: lines name one repo and ref" 1 "$(printf '%s\n' "$refs" | grep -c .)"
uses_repo="${refs% *}"
uses_ref="${refs#* @}"
fb_repos="$(grep -hoE "job\.workflow_repository \|\| '[^']+'" "$wf"/plugin-*.yml | sed -E "s/.*'([^']+)'/\1/" | sort -u || true)"
fb_refs="$(grep -hoE "job\.workflow_sha \|\| '[^']+'" "$wf"/plugin-*.yml | sed -E "s/.*'([^']+)'/\1/" | sort -u || true)"
check "workflow_repository fallback equals the uses: repo" "$uses_repo" "$fb_repos"
check "workflow_sha fallback equals the uses: ref" "$uses_ref" "$fb_refs"
check "no uses: names the validate action or a shared workflow without ci/ or plugin- paths" 0 \
  "$(grep -hE 'uses: *rjstone/' "$wf"/plugin-*.yml | grep -vcE '/\.github/workflows/plugin-[a-z-]+\.yml@|/ci/actions/validate@' || true)"

# The old repo name appears nowhere (README.md and AGENTS.md of ci/ are rewritten later).
old="$(grep -rIl 'rjstone/plugin''-ci' "$wf"/plugin-*.yml "$wf"/ci-self-test.yml "$ROOT/ci" \
  | grep -vE '/ci/(README|AGENTS)\.md$' || true)"
check "the old repo name is gone" "" "$old"

# Scripts are fetched into the temp dir and run from its ci/scripts folder.
check "no run: uses the old scripts path" 0 \
  "$(cat "$wf"/plugin-*.yml | grep -cE 'plugin-ci/(scripts|actions)/' || true)"

# The release gate runs in plan, after the release commit is prepared; the npm dispatch has only actions: write.
rel="$wf/plugin-release.yml"
check "plan runs release-gate.sh after Prepare the release commit" 1 \
  "$(awk '/Prepare the release commit/ {p=1} p && /release-gate\.sh/ {print 1; exit}' "$rel" | grep -c 1 || true)"
job_block() { awk -v j="$2" '$0 ~ "^  " j ":" {on=1; next} on && /^  [A-Za-z_-]+:/ {exit} on' "$1"; }
sn="$(job_block "$rel" start-npm-publish)"
check "start-npm-publish needs publish" 1 "$(printf '%s\n' "$sn" | grep -cE 'needs: \[plan, publish\]' || true)"
check "start-npm-publish has only actions: write" "actions: write" \
  "$(printf '%s\n' "$sn" | awk '/^    permissions:/ {p=1; next} p && /^      [a-z-]+:/ {print $1" "$2; next} p {exit}')"
check 'start-check comment starts with "start-check, for the status and badges:"' 1 \
  "$(grep -c '^  # start-check, for the status and badges:' "$rel" || true)"

finish
