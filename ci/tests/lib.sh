# shellcheck shell=bash
# Test helpers, sourced by every tests/test-*.sh.
# Provides: TMP (fresh temp dir, removed on exit), check NAME EXPECTED ACTUAL, finish.

# Repo root: the parent of ci/ (tests run with ci/ as the working directory).
# shellcheck disable=SC2034
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

PASS=0
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

check() {
  local name="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "ok - $name"
    PASS=$((PASS + 1))
  else
    echo "not ok - $name"
    echo "  expected: [$expected]"
    echo "  actual:   [$actual]"
    FAIL=$((FAIL + 1))
  fi
}

finish() {
  echo "# pass $PASS"
  echo "# fail $FAIL"
  [ "$FAIL" -eq 0 ]
}
