#!/usr/bin/env bash
# Tests for scripts/count-tests.sh. Run from the repo root (tests/run.sh does).
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

out() { bash scripts/count-tests.sh "$@" | tr '\n' ' '; }
L=tests/fixtures/logs
check "node:test TAP"            "passed=15 failed=0 " "$(out $L/node-tap.log)"
check "unittest OK with skips"   "passed=10 failed=0 " "$(out $L/unittest-ok.log)"
check "unittest FAILED"          "passed=6 failed=3 "  "$(out $L/unittest-failed.log)"
check "expected failures are not failures" "passed=7 failed=0 " "$(out $L/unittest-expected.log)"
check "NO TESTS RAN"             "passed=0 failed=0 "  "$(out $L/unittest-none.log)"
check "claude plugin test, 'Ran N tests across' not read as unittest" "passed=36 failed=0 " "$(out $L/plugin-test.log)"
check "CR and ANSI codes"        "passed=3 failed=1 "  "$(out $L/crlf-ansi.log)"
check "several logs are added up" "passed=61 failed=0 " "$(out $L/node-tap.log $L/unittest-ok.log $L/plugin-test.log)"
check "two summaries in one log" "passed=30 failed=0 " "$(cat $L/node-tap.log $L/node-tap.log > "$TMP/two.log"; out "$TMP/two.log")"
check "last line without a trailing newline" "passed=2 failed=1 " "$(out $L/no-trailing-newline.log)"
check "missing log"              "passed=0 failed=0 "  "$(out /nonexistent.log)"
finish
