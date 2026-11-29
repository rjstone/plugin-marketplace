#!/usr/bin/env bash
# Print README badge lines (name|label|message|color, with an optional |logo) for
# scripts/badges.sh.
#
# Environment:
#   RESULT        the check job's result: success, failure, cancelled, ...
#   PASSED, FAILED test counts (from scripts/count-tests.sh)
#   PLUGIN_JSON   path to a plugin manifest with "version" and "license" (may not exist)
#   EXTRA_BADGES  more badge lines, one per line (may be empty or unset)
#
# Always exits 0. An invalid or duplicate extra line is dropped, with a note on stderr.
set -euo pipefail

result=${RESULT:-}
passed=${PASSED:-0}
failed=${FAILED:-0}
manifest=${PLUGIN_JSON:-}
logos="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/badges/logos"

case "$result" in
  success) echo "check|check|passing|brightgreen|githubactions" ;;
  failure) echo "check|check|failing|red|githubactions" ;;
  *) echo "check|check|${result}|lightgrey|githubactions" ;;
esac

if [ "$failed" -gt 0 ]; then
  echo "tests|tests|${failed} failed|red"
elif [ "$passed" -gt 0 ]; then
  echo "tests|tests|${passed} passed|brightgreen"
fi

if [ -n "$manifest" ] && [ -f "$manifest" ]; then
  version=$(jq -r '.version // empty' "$manifest" 2>/dev/null || true)
  license=$(jq -r '.license // empty' "$manifest" 2>/dev/null || true)
  if [ -z "$version" ]; then :
  elif [[ "$version" =~ ^[0-9A-Za-z.+-]+$ ]]; then echo "version|version|v${version}|blue"
  else echo "badge-spec.sh: left out the version badge: unexpected characters in the version" >&2; fi
  if [ -z "$license" ]; then :
  elif [[ "$license" =~ ^[0-9A-Za-z.+\ ()-]+$ ]]; then echo "license|license|${license}|blue"
  else echo "badge-spec.sh: left out the license badge: unexpected characters in the license" >&2; fi
fi

seen=" "
while IFS= read -r line || [ -n "$line" ]; do
  [ -n "$line" ] || continue
  name=${line%%|*}
  if ! [[ "$line" =~ ^[a-z0-9-]+\|[^|]+\|[^|]+\|[#A-Za-z0-9]+(\|[a-z0-9]+)?$ ]]; then
    echo "badge-spec.sh: dropped invalid badge line: $line" >&2
    continue
  fi
  logo=""
  if [[ "$line" =~ ^[^|]+\|[^|]+\|[^|]+\|[^|]+\|([a-z0-9]+)$ ]]; then logo=${BASH_REMATCH[1]}; fi
  if [ -n "$logo" ] && [ ! -f "$logos/$logo.svg" ]; then
    echo "badge-spec.sh: dropped a badge line with an unknown logo: $line" >&2
    continue
  fi
  case "$name" in
    check|tests|version|license)
      echo "badge-spec.sh: dropped badge line with a reserved name: $line" >&2
      continue ;;
  esac
  case "$seen" in
    *" $name "*)
      echo "badge-spec.sh: dropped a duplicate badge line: $line" >&2
      continue ;;
  esac
  seen="$seen$name "
  echo "$line"
done <<< "${EXTRA_BADGES:-}"
exit 0
