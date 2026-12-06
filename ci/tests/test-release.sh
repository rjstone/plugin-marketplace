#!/usr/bin/env bash
# Tests for scripts/release-plan.sh (which release path a run takes, and for which version) and
# scripts/release-prepare.sh (the release commit of the manual path, as a patch).
# Run from the repo root (tests/run.sh does). Uses throwaway local git repos, no network.
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PLAN="$PWD/scripts/release-plan.sh"
PREPARE="$PWD/scripts/release-prepare.sh"
GATE="$PWD/scripts/release-gate.sh"

# new_repo NAME VERSION [TAG...]: a repo on "main" whose manifest and changelog say VERSION, with
# TAGs on its first commit. Prints the path.
new_repo() {
  local dir="$TMP/$1" version="$2"
  shift 2
  mkdir -p "$dir/.claude-plugin" "$dir/scripts"
  git init -q -b main "$dir"
  git -C "$dir" config user.name t
  git -C "$dir" config user.email t@example.com
  printf '{\n  "name": "demo",\n  "version": "%s"\n}\n' "$version" > "$dir/.claude-plugin/plugin.json"
  printf '# Changelog\n\n## [%s] - 2026-01-01\n' "$version" > "$dir/CHANGELOG.md"
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "first"
  for t in "$@"; do git -C "$dir" tag "$t"; done
  echo "$dir"
}

# plan DIR KEY=VALUE...: run release-plan.sh in DIR with a clean set of inputs plus the given ones.
# Prints the outputs (mode=..., version=..., tag=...) on one line, or "exit N" when it fails.
plan() {
  local dir="$1" out status=0
  shift
  out=$(cd "$dir" && env -u GITHUB_OUTPUT EVENT=push REF_TYPE=branch REF_NAME=main \
    DEFAULT_BRANCH=main HEAD_MESSAGE="" INPUT_VERSION="" INPUT_BUMP="" \
    MANIFEST=.claude-plugin/plugin.json "$@" bash "$PLAN" 2>/dev/null) || status=$?
  if [ "$status" -ne 0 ]; then echo "exit $status"; else echo "$out" | tr '\n' ' ' | sed 's/ $//'; fi
}

# --- a pushed tag -----------------------------------------------------------------------------
r=$(new_repo tagged 1.2.3 v1.2.3)
check "tag push: publishes that tag" "mode=tag version=1.2.3 tag=v1.2.3" \
  "$(plan "$r" REF_TYPE=tag REF_NAME=v1.2.3)"
check "tag push: tag differs from the manifest" "exit 1" "$(plan "$r" REF_TYPE=tag REF_NAME=v1.2.4)"
check "tag push: not a release tag" "exit 1" "$(plan "$r" REF_TYPE=tag REF_NAME=nightly)"

# --- a pushed release commit --------------------------------------------------------------------
r=$(new_repo commit 1.3.0 v1.2.3)
check "release commit: tags and publishes" "mode=commit version=1.3.0 tag=v1.3.0" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.3.0")"
check "release commit: only the first line counts" "mode=commit version=1.3.0 tag=v1.3.0" \
  "$(plan "$r" HEAD_MESSAGE="$(printf 'chore(release): v1.3.0\n\nCo-Authored-By: someone')")"
check "release commit: message version differs from the manifest" "exit 1" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.4.0")"
check "release commit: text after the version" "exit 1" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.3.0 and more")"
check "release commit: not a release message" "exit 1" "$(plan "$r" HEAD_MESSAGE="fix: a bug")"
check "release commit: not the default branch" "exit 1" \
  "$(plan "$r" REF_NAME=feature HEAD_MESSAGE="chore(release): v1.3.0")"

r=$(new_repo commit-old 1.2.0 v1.2.3)
check "release commit: version not above the newest tag" "exit 1" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.2.0")"

r=$(new_repo commit-nolog 1.3.0 v1.2.3)
printf '# Changelog\n\n## [1.2.3] - 2026-01-01\n' > "$r/CHANGELOG.md"
git -C "$r" commit -q -am "changelog without the release"
check "release commit: changelog has no section for it" "exit 1" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.3.0")"

r=$(new_repo commit-done 1.3.0 v1.3.0)
check "release commit: already tagged at this commit does nothing" "mode=none version=1.3.0 tag=v1.3.0" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.3.0")"
git -C "$r" commit -q --allow-empty -m "chore(release): v1.3.0"
check "release commit: tag exists on another commit" "exit 1" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v1.3.0")"

r=$(new_repo commit-first 0.1.0)
check "release commit: first release, no tags yet" "mode=commit version=0.1.0 tag=v0.1.0" \
  "$(plan "$r" HEAD_MESSAGE="chore(release): v0.1.0")"

# --- a manual run -------------------------------------------------------------------------------
r=$(new_repo manual 1.2.3 v1.2.3 v1.2.0 0.9.0)
check "manual: patch" "mode=dispatch version=1.2.4 tag=v1.2.4" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=patch)"
check "manual: minor" "mode=dispatch version=1.3.0 tag=v1.3.0" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=minor)"
check "manual: major" "mode=dispatch version=2.0.0 tag=v2.0.0" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=major)"
check "manual: no bump given means patch" "mode=dispatch version=1.2.4 tag=v1.2.4" \
  "$(plan "$r" EVENT=workflow_dispatch)"
check "manual: a version wins over the bump" "mode=dispatch version=1.5.0 tag=v1.5.0" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=major INPUT_VERSION=1.5.0)"
check "manual: a version may start with v" "mode=dispatch version=1.5.0 tag=v1.5.0" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_VERSION=v1.5.0)"
check "manual: version not above the newest tag" "exit 1" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_VERSION=1.2.3)"
check "manual: not a version" "exit 1" "$(plan "$r" EVENT=workflow_dispatch INPUT_VERSION=1.5)"
check "manual: unknown bump" "exit 1" "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=huge)"
check "manual: not the default branch" "exit 1" \
  "$(plan "$r" EVENT=workflow_dispatch REF_NAME=feature INPUT_BUMP=patch)"

r=$(new_repo manual-ahead 1.4.0 v1.2.3)
check "manual: bumps from the manifest when it is ahead of the tags" \
  "mode=dispatch version=1.4.1 tag=v1.4.1" "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=patch)"

r=$(new_repo manual-first 0.1.0)
check "manual: no tags yet, bumps from the manifest" "mode=dispatch version=0.2.0 tag=v0.2.0" \
  "$(plan "$r" EVENT=workflow_dispatch INPUT_BUMP=minor)"

check "an event it does not know" "exit 1" "$(plan "$r" EVENT=pull_request)"

# --- outputs go to GITHUB_OUTPUT when it is set ---------------------------------------------------
r=$(new_repo output 1.2.3 v1.2.3)
(cd "$r" && EVENT=push REF_TYPE=tag REF_NAME=v1.2.3 DEFAULT_BRANCH=main HEAD_MESSAGE="" \
  INPUT_VERSION="" INPUT_BUMP="" MANIFEST=.claude-plugin/plugin.json GITHUB_OUTPUT="$TMP/out.txt" \
  bash "$PLAN" > /dev/null 2>&1)
check "writes GITHUB_OUTPUT" "mode=tag version=1.2.3 tag=v1.2.3" "$(tr '\n' ' ' < "$TMP/out.txt" | sed 's/ $//')"

# --- release-prepare.sh ---------------------------------------------------------------------------
# prepare DIR VERSION: run release-prepare.sh; prints "ok" or "exit N".
prepare() {
  local status=0
  (cd "$1" && bash "$PREPARE" "$2" .claude-plugin/plugin.json "$TMP/$(basename "$1").patch" > /dev/null 2>&1) || status=$?
  if [ "$status" -ne 0 ]; then echo "exit $status"; else echo ok; fi
}

# A repo's own scripts/release.sh: sets the manifest version and adds a changelog section.
good_script() {
  cat > "$1/scripts/release.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
sed -i "s/\"version\": \"[^\"]*\"/\"version\": \"$1\"/" .claude-plugin/plugin.json
printf '# Changelog\n\n## [%s] - 2026-02-02\n' "$1" > CHANGELOG.md
EOF
  git -C "$1" add -A
  git -C "$1" commit -q -m "release script"
}

r=$(new_repo prep 1.2.3 v1.2.3)
good_script "$r"
check "prepare: runs the repo's release script" "ok" "$(prepare "$r" 1.2.4)"
check "prepare: the patch sets the version" 1 "$(grep -c '^+  "version": "1.2.4"' "$TMP/prep.patch")"
check "prepare: the patch has the changelog" 1 "$(grep -c '^+## \[1.2.4\]' "$TMP/prep.patch")"
# The patch applies to a clean copy of the commit it was made from.
git clone -q "$r" "$TMP/prep-clone"
git -C "$TMP/prep-clone" reset -q --hard HEAD
check "prepare: the patch applies cleanly" "ok" \
  "$(git -C "$TMP/prep-clone" apply --index "$TMP/prep.patch" && echo ok)"

r=$(new_repo prep-none 1.2.3 v1.2.3)
check "prepare: no scripts/release.sh" "exit 1" "$(prepare "$r" 1.2.4)"

r=$(new_repo prep-wrong 1.2.3 v1.2.3)
good_script "$r"
# This script ignores the version it was given.
printf 'sed -i "s/\\"version\\": \\"[^\\"]*\\"/\\"version\\": \\"9.9.9\\"/" .claude-plugin/plugin.json\n' >> "$r/scripts/release.sh"
git -C "$r" commit -q -am "wrong version"
check "prepare: the script set another version" "exit 1" "$(prepare "$r" 1.2.4)"

r=$(new_repo prep-nolog 1.2.3 v1.2.3)
good_script "$r"
sed -i '/Changelog/d' "$r/scripts/release.sh"
git -C "$r" commit -q -am "no changelog"
check "prepare: the changelog has no section for it" "exit 1" "$(prepare "$r" 1.2.4)"

r=$(new_repo prep-workflow 1.2.3 v1.2.3)
good_script "$r"
printf 'mkdir -p .github/workflows\necho x > .github/workflows/evil.yml\n' >> "$r/scripts/release.sh"
git -C "$r" commit -q -am "touches workflows"
check "prepare: refuses a change under .github/" "exit 1" "$(prepare "$r" 1.2.4)"

r=$(new_repo prep-fail 1.2.3 v1.2.3)
good_script "$r"
printf 'exit 7\n' >> "$r/scripts/release.sh"
git -C "$r" commit -q -am "fails"
check "prepare: the script fails" "exit 1" "$(prepare "$r" 1.2.4)"

check "prepare: not a version" "exit 2" "$(prepare "$r" 1.2)"

# --- the release gate ---------------------------------------------------------------------------
# gate DIR: run release-gate.sh in DIR with CI_BASE_SHA and CI_BADGES set; prints "exit N".
gate() {
  local status=0
  (cd "$1" && CI_BASE_SHA=abc CI_BADGES=1 bash "$GATE" >"$TMP/gate.out" 2>&1) || status=$?
  echo "exit $status"
}

r=$(new_repo gate-ok 1.2.3 v1.2.3)
# shellcheck disable=SC2016  # deliberate: the fixture script must expand these itself
printf 'echo "base=${CI_BASE_SHA-unset} badges=${CI_BADGES-unset}" > gate-seen.txt\n' > "$r/scripts/ci.sh"
check "gate: runs scripts/ci.sh and passes" "exit 0" "$(gate "$r")"
check "gate: ci.sh ran" 1 "$([ -f "$r/gate-seen.txt" ] && echo 1 || echo 0)"
check "gate: ci.sh sees CI_BASE_SHA and CI_BADGES unset" "base=unset badges=unset" "$(cat "$r/gate-seen.txt")"

r=$(new_repo gate-fail 1.2.3 v1.2.3)
printf 'exit 5\n' > "$r/scripts/ci.sh"
check "gate: fails when ci.sh fails" "exit 5" "$(gate "$r")"

r=$(new_repo gate-none 1.2.3 v1.2.3)
check "gate: passes without scripts/ci.sh" "exit 0" "$(gate "$r")"
check "gate: prints a notice without scripts/ci.sh" 1 "$(grep -c '^::notice::no scripts/ci.sh' "$TMP/gate.out")"

finish
