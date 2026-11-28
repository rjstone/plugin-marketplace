#!/usr/bin/env bash
# Tests for scripts/run-template-drift.sh, with throwaway local git repos standing in for the
# template (no network). Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SCRIPT="$PWD/scripts/run-template-drift.sh"

# make_template NAME BRANCH [SCRIPT_BODY]: a repo at $TMP/remotes/own/NAME with one commit on
# BRANCH; with SCRIPT_BODY it holds scripts/template-drift.sh.
make_template() {
  local dir="$TMP/remotes/own/$1"
  mkdir -p "$dir/scripts"
  git init -q -b "$2" "$dir"
  echo readme > "$dir/README.md"
  if [ $# -ge 3 ]; then printf '%s\n' "$3" > "$dir/scripts/template-drift.sh"; fi
  git -C "$dir" add -A
  git -C "$dir" -c user.name=t -c user.email=t@example.com commit -q -m init
}

# run REPO [GITHUB_REPOSITORY]: run the script from an empty folder; sets OUT and STATUS.
run() {
  mkdir -p "$TMP/work"
  STATUS=0
  OUT="$(cd "$TMP/work" && TEMPLATE_REPO="$1" GITHUB_REPOSITORY="${2:-own/some-plugin}" \
    TEMPLATE_BASE_URL="file://$TMP/remotes" bash "$SCRIPT" 2>&1)" || STATUS=$?
}

# shellcheck disable=SC2016  # the stub script expands this, not the test
make_template ok maintenance 'echo "drift ran in $(basename "$PWD")"'
run own/ok
check "runs the script from the caller's folder" "drift ran in work" "$OUT"
check "exit 0" 0 "$STATUS"

make_template failing maintenance 'echo boom; exit 3'
run own/failing
check "a failing script is a warning in a plugin repo" 0 "$STATUS"
check "the warning names the exit code" 1 "$(grep -c '^::warning::template drift: the script from own/failing exited 3$' <<<"$OUT")"
run own/failing own/failing
check "a failing script fails in the template itself" 3 "$STATUS"

make_template nobranch main 'echo should not run'
run own/nobranch
check "no maintenance branch: exit 0" 0 "$STATUS"
check "no maintenance branch: warning" "::warning::template drift: could not fetch the maintenance branch of own/nobranch" "$OUT"

make_template noscript maintenance
run own/noscript
check "no script: exit 0" 0 "$STATUS"
check "no script: warning" "::warning::template drift: own/noscript has no scripts/template-drift.sh on its maintenance branch" "$OUT"

for bad in '' 'noslash' 'a/b/c' '../x/y' 'own/..' '-o/x' 'own/a b' 'own/a;b'; do
  run "$bad"
  check "bad template-repo [$bad] is refused" "1 ::error::bad template-repo" "$STATUS $OUT"
done

finish
