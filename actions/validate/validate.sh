#!/usr/bin/env bash
# Validate a Claude Code plugin with a pinned Claude Code CLI. Run from the repo root.
# Environment: PLUGIN_PATH (.), VALIDATE_DIRECTORY (true), PLUGIN_TESTS (false), CLAUDE_CMD.
# Runs every selected command, even after a failure, and exits 1 if any failed.
set -euo pipefail

plugin_path="${PLUGIN_PATH:-.}"
validate_directory="${VALIDATE_DIRECTORY:-true}"
plugin_tests="${PLUGIN_TESTS:-false}"

# The pinned CLI version is the exact version in package.json beside this script, where
# Dependabot can update it. Nothing is installed from that file: npx fetches the version.
claude_cmd="${CLAUDE_CMD:-}"
if [ -z "$claude_cmd" ]; then
  manifest="$(dirname "${BASH_SOURCE[0]}")/package.json"
  version="$(sed -n 's/.*"@anthropic-ai\/claude-code": *"\([^"]*\)".*/\1/p' "$manifest")"
  if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "::error::no exact @anthropic-ai/claude-code version in $manifest"
    exit 1
  fi
  claude_cmd="npx -y @anthropic-ai/claude-code@$version"
fi

# CLAUDE_CMD may be several words (a command and its arguments): split it into an array on purpose.
read -r -a claude <<< "$claude_cmd"

failed=0
run() {
  echo "::group::claude $*"
  if ! "${claude[@]}" "$@"; then
    echo "::error::claude $* failed"
    failed=1
  fi
  echo "::endgroup::"
}

run plugin validate .
if [ "$validate_directory" != "false" ]; then
  run plugin validate "$plugin_path" --profile directory
fi
if [ "$plugin_tests" = "true" ]; then
  run plugin test "$plugin_path"
fi
exit "$failed"
