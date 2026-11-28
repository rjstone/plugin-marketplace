#!/usr/bin/env bash
# Tests for scripts/badge-spec.sh and scripts/badges.sh. Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# spec: run badge-spec.sh with the environment given on the call; join output lines with ";".
spec() { env "$@" bash scripts/badge-spec.sh 2>/dev/null | tr '\n' ';'; }

M="$TMP/plugin.json"
M2="$TMP/plugin2.json"
echo '{"version":"1.2.3","license":"MIT"}' > "$M"
echo '{"version":"1.2.3"}' > "$M2"

check "success with counts" "check|check|passing|brightgreen;tests|tests|15 passed|brightgreen;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=success PASSED=15 FAILED=0 PLUGIN_JSON="$M")"
check "failure with failed tests" "check|check|failing|red;tests|tests|2 failed|red;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=failure PASSED=13 FAILED=2 PLUGIN_JSON="$M")"
check "cancelled, no tests found" "check|check|cancelled|lightgrey;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=cancelled PASSED=0 FAILED=0 PLUGIN_JSON="$M")"
check "no license in the manifest" "check|check|passing|brightgreen;version|version|v1.2.3|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$M2")"
check "no manifest" "check|check|passing|brightgreen;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent)"
check "extra lines are appended" "check|check|passing|brightgreen;python|python|3.x stdlib|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES='python|python|3.x stdlib|blue')"
check "bad extra lines are dropped" "check|check|passing|brightgreen;skills|skills|26|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES=$'check|check|hacked|red\n\ntoo|few|fields\nBad Name|x|y|blue\nskills|skills|26|blue\na|b|c|d|e')"

check "duplicate extra name keeps the first" "check|check|passing|brightgreen;skills|skills|1|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES=$'skills|skills|1|blue\nskills|skills|2|blue')"
echo '{"version":"1|x","license":"MIT"}' > "$TMP/pv.json"
check "version with a pipe leaves the badge out" "check|check|passing|brightgreen;license|license|MIT|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$TMP/pv.json")"
printf '{"version":"1.2.3","license":"MIT\\nevil|x|y|red"}' > "$TMP/pl.json"
check "license with a newline leaves the badge out" "check|check|passing|brightgreen;version|version|v1.2.3|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$TMP/pl.json")"

# badges.sh, with a fake npx that prints an SVG.
mkdir -p "$TMP/bin"
printf '#!/usr/bin/env bash\necho "<svg/>"\n' > "$TMP/bin/npx"
chmod +x "$TMP/bin/npx"
printf 'check|check|passing|brightgreen\ntests|tests|3 passed|brightgreen\n' > "$TMP/spec.txt"

check "renders one file per line" "check.svg tests.svg " "$(PATH="$TMP/bin:$PATH" bash scripts/badges.sh "$TMP/spec.txt" "$TMP/out" >/dev/null; (cd "$TMP/out" && printf '%s ' *))"
check "rejects a bad badge name" "1" "$(printf 'Bad Name|x|y|blue\n' > "$TMP/bad.txt"; PATH="$TMP/bin:$PATH" bash scripts/badges.sh "$TMP/bad.txt" "$TMP/out2" >/dev/null 2>&1 || echo $?)"
finish
