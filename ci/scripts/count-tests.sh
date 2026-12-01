#!/usr/bin/env bash
# Counts passed and failed tests in CI logs and prints "passed=N" then "failed=N".
#
# Usage: count-tests.sh LOG...
#
# A missing log counts as empty. Recognised summaries (whole lines, after CR and
# ANSI escapes are removed):
#   node:test (TAP)      "# pass N", "# fail N"
#   claude plugin test   " N pass", " N fail"
#   unittest             "Ran N test(s) in Xs", then OK / FAILED / NO TESTS RAN
#                        with "(failures=F, errors=E, skipped=S, ...)"
# For unittest: failed = failures + errors, passed = ran - failures - errors - skipped.
# node:test's spec reporter form is not handled: output piped through tee is TAP.
set -euo pipefail

logs=()
for f in "$@"; do
  [ -f "$f" ] && logs+=("$f")
done

passed=0
failed=0
if [ "${#logs[@]}" -gt 0 ]; then
  result="$(
    for f in "${logs[@]}"; do
      # Strip CR and ANSI colour/cursor escapes, then mark the end of each log.
      sed -e 's/\r$//' -e 's/\x1b\[[0-9;]*[A-Za-z]//g' "$f"
      printf '\n@@END@@\n'
    done | awk '
      function key(list, name,   n, parts, i, kv) {
        n = split(list, parts, /, */)
        for (i = 1; i <= n; i++) {
          split(parts[i], kv, "=")
          if (kv[1] == name && kv[2] ~ /^[0-9]+$/) return kv[2] + 0
        }
        return 0
      }
      /^@@END@@$/ { ran = -1; next }
      /^# pass [0-9]+$/ { passed += $3; next }
      /^# fail [0-9]+$/ { failed += $3; next }
      /^ +[0-9]+ pass$/ { passed += $1; next }
      /^ +[0-9]+ fail$/ { failed += $1; next }
      /^Ran [0-9]+ tests? in [0-9.]+s$/ { ran = $2 + 0; next }
      ran >= 0 && /^$/ { next }
      ran >= 0 {
        if ($0 ~ /^NO TESTS RAN/) {
          # nothing ran
        } else if ($0 ~ /^OK( \(.*\))?$/ || $0 ~ /^FAILED \(.*\)$/) {
          list = $0
          sub(/^[A-Z]+ ?\(/, "", list)
          sub(/\)$/, "", list)
          f = key(list, "failures"); e = key(list, "errors"); s = key(list, "skipped")
          failed += f + e
          passed += ran - f - e - s
        }
        ran = -1
      }
      BEGIN { ran = -1 }
      END { print passed + 0, failed + 0 }
    '
  )"
  passed="${result% *}"
  failed="${result#* }"
fi

echo "passed=$passed"
echo "failed=$failed"
