#!/usr/bin/env bash
# Fetches the "maintenance" branch of the template a plugin repo was made from and runs its
# scripts/template-drift.sh from the current folder (the plugin repo's root). The script and the
# list of shared files live on that branch, so plugin repos carry no copy.
# Env: TEMPLATE_REPO (owner/repo, required), GITHUB_REPOSITORY, TEMPLATE_BASE_URL (tests only).
# A plugin repo never fails here: a fetch problem or a failing script is a warning. In the
# template itself (GITHUB_REPOSITORY = TEMPLATE_REPO) the script's exit code is passed on, so
# the template can fail on a broken list.
set -euo pipefail

repo="${TEMPLATE_REPO:-}"
if ! [[ "$repo" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*/[A-Za-z0-9_.-]+$ ]] || [[ "$repo" == *..* ]]; then
  echo "::error::bad template-repo"
  exit 1
fi
base="${TEMPLATE_BASE_URL:-https://github.com}"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
if ! git clone -q --depth 1 --branch maintenance "$base/$repo" "$tmp/template" >/dev/null 2>&1; then
  echo "::warning::template drift: could not fetch the maintenance branch of $repo"
  exit 0
fi
script="$tmp/template/scripts/template-drift.sh"
if [ ! -f "$script" ]; then
  echo "::warning::template drift: $repo has no scripts/template-drift.sh on its maintenance branch"
  exit 0
fi

status=0
bash "$script" || status=$?
if [ "$status" -ne 0 ] && [ "${GITHUB_REPOSITORY:-}" != "$repo" ]; then
  echo "::warning::template drift: the script from $repo exited $status"
  exit 0
fi
exit "$status"
