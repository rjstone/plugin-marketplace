#!/usr/bin/env bash
# Validate a Claude Code plugin with a pinned Claude Code CLI. Run from the repo root.
# Environment: PLUGIN_PATH (.), VALIDATE_DIRECTORY (true), PLUGIN_TESTS (false), CLAUDE_CMD.
# Runs every selected command, even after a failure, and exits 1 if any failed.
set -euo pipefail

plugin_path="${PLUGIN_PATH:-.}"
validate_directory="${VALIDATE_DIRECTORY:-true}"
plugin_tests="${PLUGIN_TESTS:-false}"
claude_cmd="${CLAUDE_CMD:-npx -y @anthropic-ai/claude-code@2.1.332}"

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
