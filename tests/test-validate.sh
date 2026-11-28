#!/usr/bin/env bash
# Tests for scripts/version-guard.sh and actions/validate/validate.sh. Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Stub CLI: record the arguments as one line; fail when the line matches the regex in STUB_FAIL.
mkdir -p "$TMP/npxbin"
cat > "$TMP/claude" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$TMP_CALLS"
if [ -n "${STUB_FAIL:-}" ] && [[ "$*" =~ $STUB_FAIL ]]; then exit 1; fi
exit 0
STUB
chmod +x "$TMP/claude"
cp "$TMP/claude" "$TMP/npxbin/npx"
export TMP_CALLS="$TMP/calls"

# run: clear the call log, then run validate.sh with the environment set on the call.
run() { : > "$TMP/calls"; bash actions/validate/validate.sh >/dev/null 2>&1; }
# calls: the recorded calls, joined with ";".
calls() { tr '\n' ';' < "$TMP/calls"; }

M="$TMP/plugin.json"
M0="$TMP/plugin0.json"
echo '{"name":"x","version":"1.2.3"}' > "$M"
echo '{"name":"x"}' > "$M0"
# guard: print only the exit code. guard_msg: the exit code, a space, then the ::error:: line.
guard() { local rc=0; bash scripts/version-guard.sh "$1" "$2" >/dev/null 2>&1 || rc=$?; echo "$rc"; }
guard_msg() { local rc=0 out; out="$(bash scripts/version-guard.sh "$1" "$2" 2>&1)" || rc=$?; echo "$rc $(grep '^::error::' <<<"$out")"; }

check "default: root, then the directory profile" "plugin validate .;plugin validate . --profile directory;" "$(CLAUDE_CMD=$TMP/claude run; calls)"
check "directory profile off" "plugin validate .;" "$(CLAUDE_CMD=$TMP/claude VALIDATE_DIRECTORY=false run; calls)"
check "plugin path and tests" "plugin validate .;plugin validate claude-code/x --profile directory;plugin test claude-code/x;" "$(CLAUDE_CMD=$TMP/claude PLUGIN_PATH=claude-code/x PLUGIN_TESTS=true run; calls)"
check "a failure does not stop the rest, and the exit code is 1" "1 plugin validate .;plugin validate . --profile directory;" "$(CLAUDE_CMD=$TMP/claude STUB_FAIL='validate \.$' run; echo -n "$? "; calls)"
# The pin is the exact version in actions/validate/package.json (Dependabot updates it there).
pin="$(sed -n 's/.*"@anthropic-ai\/claude-code": *"\([^"]*\)".*/\1/p' actions/validate/package.json)"
check "the pin is an exact version" 1 "$(grep -cE '^[0-9]+\.[0-9]+\.[0-9]+$' <<<"$pin")"
check "the default command is the pinned CLI" "-y @anthropic-ai/claude-code@$pin plugin validate .;" "$(PATH="$TMP/npxbin:$PATH" VALIDATE_DIRECTORY=false run; calls)"

check "guard: v tag matches"       "0" "$(guard v1.2.3 "$M")"
check "guard: bare tag matches"    "0" "$(guard 1.2.3 "$M")"
check "guard: mismatch"            "1 ::error::tag v0.1.1 does not match version 1.2.3 in $M" "$(guard_msg v0.1.1 "$M")"
check "guard: no manifest"         "1 ::error::no plugin manifest at /nonexistent/plugin.json" "$(guard_msg v1.2.3 /nonexistent/plugin.json)"
check "guard: manifest without a version" "1 ::error::no version in $M0" "$(guard_msg v1.2.3 "$M0")"
finish
