#!/usr/bin/env bash
# Tests for scripts/npm-verify.sh (is this ref a release tag on a release commit on the default
# branch, and does it equal the package's version). Run from the repo root (tests/run.sh does).
# Uses throwaway local git repos with a bare origin, no network.
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

VERIFY="$PWD/scripts/npm-verify.sh"

# new_repo NAME VERSION SUBJECT: a repo on "main" with a bare origin, whose pkg/package.json says
# VERSION, committed with SUBJECT and pushed. Prints the path.
new_repo() {
  local dir="$TMP/$1" version="$2" subject="$3"
  git init -q --bare -b main "$TMP/$1.git"
  mkdir -p "$dir/pkg"
  git init -q -b main "$dir"
  git -C "$dir" config user.name t
  git -C "$dir" config user.email t@example.com
  git -C "$dir" remote add origin "$TMP/$1.git"
  printf '{\n  "name": "demo",\n  "version": "%s"\n}\n' "$version" > "$dir/pkg/package.json"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "$subject"
  git -C "$dir" -c push.negotiate=false push -q origin main
  echo "$dir"
}

# verify DIR KEY=VALUE...: run npm-verify.sh pkg in DIR as a pushed tag v1.2.3 on main, with the
# given overrides. Prints "exit N: <last output line>" on failure, the first output line on success.
verify() {
  local dir="$1" out status=0
  shift
  out=$(cd "$dir" && env REF_TYPE=tag REF_NAME=v1.2.3 DEFAULT_BRANCH=main "$@" bash "$VERIFY" pkg 2>&1) || status=$?
  if [ "$status" -ne 0 ]; then echo "exit $status: $(echo "$out" | tail -n 1)"; else echo "$out" | head -n 1; fi
}

r=$(new_repo ok 1.2.3 "chore(release): v1.2.3")
check "release tag on main with matching version passes" "v1.2.3: release commit on main" "$(verify "$r")"
check "branch ref is refused" "exit 1: run this workflow on a vX.Y.Z tag, not on branch main" \
  "$(verify "$r" REF_TYPE=branch REF_NAME=main)"
check "non-semver tag is refused" "exit 1: run this workflow on a vX.Y.Z tag, not on tag nightly" \
  "$(verify "$r" REF_NAME=nightly)"

r=$(new_repo plain 1.2.3 "fix: something")
check "tag not on a chore(release) commit is refused" \
  "exit 1: ::error::v1.2.3 is not on a release commit (subject: fix: something)" "$(verify "$r")"

# A release commit that was never pushed to origin/main (a stray tag on a side branch).
r=$(new_repo side 1.2.3 "first")
git -C "$r" checkout -q -b side
git -C "$r" commit -q --allow-empty -m "chore(release): v1.2.3"
check "release commit not in origin/main history is refused" \
  "exit 1: ::error::v1.2.3 is not on main's history" "$(verify "$r")"

r=$(new_repo mismatch 1.2.4 "chore(release): v1.2.3")
check "tag != package.json version is refused" "exit 1: tag v1.2.3 != pkg/package.json version 1.2.4" \
  "$(verify "$r")"

finish
