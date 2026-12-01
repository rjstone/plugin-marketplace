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

check "success with counts" "check|check|passing|brightgreen|githubactions;tests|tests|15 passed|brightgreen;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=success PASSED=15 FAILED=0 PLUGIN_JSON="$M")"
check "failure with failed tests" "check|check|failing|red|githubactions;tests|tests|2 failed|red;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=failure PASSED=13 FAILED=2 PLUGIN_JSON="$M")"
check "cancelled, no tests found" "check|check|cancelled|lightgrey|githubactions;version|version|v1.2.3|blue;license|license|MIT|blue;" "$(spec RESULT=cancelled PASSED=0 FAILED=0 PLUGIN_JSON="$M")"
check "no license in the manifest" "check|check|passing|brightgreen|githubactions;version|version|v1.2.3|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$M2")"
check "no manifest" "check|check|passing|brightgreen|githubactions;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent)"
check "extra lines are appended" "check|check|passing|brightgreen|githubactions;python|python|3.x stdlib|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES='python|python|3.x stdlib|blue')"
check "bad extra lines are dropped" "check|check|passing|brightgreen|githubactions;skills|skills|26|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES=$'check|check|hacked|red\n\ntoo|few|fields\nBad Name|x|y|blue\nskills|skills|26|blue\na|b|c|d|e')"

check "an extra line may name a logo" "check|check|passing|brightgreen|githubactions;scan|SkillSpector|passing|brightgreen|nvidia;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES='scan|SkillSpector|passing|brightgreen|nvidia')"
check "a bad logo name drops the line" "check|check|passing|brightgreen|githubactions;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES='scan|SkillSpector|passing|brightgreen|../x')"

check "duplicate extra name keeps the first" "check|check|passing|brightgreen|githubactions;skills|skills|1|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON=/nonexistent EXTRA_BADGES=$'skills|skills|1|blue\nskills|skills|2|blue')"
echo '{"version":"1|x","license":"MIT"}' > "$TMP/pv.json"
check "version with a pipe leaves the badge out" "check|check|passing|brightgreen|githubactions;license|license|MIT|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$TMP/pv.json")"
printf '{"version":"1.2.3","license":"MIT\\nevil|x|y|red"}' > "$TMP/pl.json"
check "license with a newline leaves the badge out" "check|check|passing|brightgreen|githubactions;version|version|v1.2.3|blue;" "$(spec RESULT=success PASSED=0 FAILED=0 PLUGIN_JSON="$TMP/pl.json")"

# badges.sh, with a stub badge command (BADGE_COMMAND) that prints an SVG, so no network is used.
printf '#!/usr/bin/env bash\necho "<svg/>"\n' > "$TMP/badge"
chmod +x "$TMP/badge"
printf 'check|check|passing|brightgreen\ntests|tests|3 passed|brightgreen\n' > "$TMP/spec.txt"

check "renders one file per line" "check.svg tests.svg " "$(BADGE_COMMAND="$TMP/badge" bash scripts/badges.sh "$TMP/spec.txt" "$TMP/out" >/dev/null; (cd "$TMP/out" && printf '%s ' *))"
check "rejects a bad badge name" "1" "$(printf 'Bad Name|x|y|blue\n' > "$TMP/bad.txt"; BADGE_COMMAND="$TMP/badge" bash scripts/badges.sh "$TMP/bad.txt" "$TMP/out2" >/dev/null 2>&1 || echo $?)"

# A fifth field names a logo: a file scripts/badges/logos/<logo>.svg must exist.
printf 'scan|SkillSpector|passing|brightgreen|nvidia\n' > "$TMP/logo.txt"
check "a known logo renders" "scan.svg " "$(BADGE_COMMAND="$TMP/badge" bash scripts/badges.sh "$TMP/logo.txt" "$TMP/out-logo" >/dev/null; (cd "$TMP/out-logo" && printf '%s ' *))"
printf 'scan|SkillSpector|passing|brightgreen|nosuchlogo\n' > "$TMP/nologo.txt"
check "an unknown logo is refused" "1" "$(BADGE_COMMAND="$TMP/badge" bash scripts/badges.sh "$TMP/nologo.txt" "$TMP/out-nologo" >/dev/null 2>&1 || echo $?)"
printf 'scan|SkillSpector|passing|brightgreen|../x\n' > "$TMP/badlogo.txt"
check "a logo name with a path is refused" "1" "$(BADGE_COMMAND="$TMP/badge" bash scripts/badges.sh "$TMP/badlogo.txt" "$TMP/out-badlogo" >/dev/null 2>&1 || echo $?)"
for f in scripts/badges/logos/*.svg; do
  check "$(basename "$f") is a one-file SVG icon" "<svg" "$(head -c 4 "$f")"
done

# badges.sh with no BADGE_COMMAND installs from the lockfile next to it, and refuses to run
# without one. A copy of the script with a package.json but no package-lock.json; a fake npm on
# PATH records any call, so the test needs no network.
mkdir -p "$TMP/nolock/badges" "$TMP/nolock-bin"
cp scripts/badges.sh "$TMP/nolock/badges.sh"
cp scripts/badges/package.json "$TMP/nolock/badges/package.json"
printf '#!/usr/bin/env bash\necho called >> "%s"\n' "$TMP/npm-calls" > "$TMP/nolock-bin/npm"
chmod +x "$TMP/nolock-bin/npm"
nolock_err=$(env -u BADGE_COMMAND PATH="$TMP/nolock-bin:$PATH" bash "$TMP/nolock/badges.sh" "$TMP/spec.txt" "$TMP/out3" 2>&1 >/dev/null; echo "exit=$?")
check "no lockfile: exits 1" "exit=1" "${nolock_err##*$'\n'}"
check "no lockfile: says why" "1" "$(grep -c 'package-lock.json' <<< "$nolock_err")"
check "no lockfile: npm is not run" "no" "$([ -e "$TMP/npm-calls" ] && echo yes || echo no)"
check "no lockfile: nothing rendered" "no" "$([ -n "$(ls -A "$TMP/out3" 2>/dev/null)" ] && echo yes || echo no)"

# The default path runs npm ci --ignore-scripts in the project folder, then the installed badge.
mkdir -p "$TMP/lock/badges"
cp scripts/badges.sh "$TMP/lock/badges.sh"
cp scripts/badges/package.json scripts/badges/package-lock.json "$TMP/lock/badges/"
cat > "$TMP/nolock-bin/npm" <<EOS
#!/usr/bin/env bash
echo "\$PWD \$*" > "$TMP/npm-args"
mkdir -p node_modules/.bin
cp "$TMP/badge" node_modules/.bin/badge
EOS
env -u BADGE_COMMAND PATH="$TMP/nolock-bin:$PATH" bash "$TMP/lock/badges.sh" "$TMP/spec.txt" "$TMP/out4" >/dev/null 2>&1 || true
check "lockfile: npm ci --ignore-scripts in the project folder" "$TMP/lock/badges ci --ignore-scripts --no-audit --no-fund" "$(cat "$TMP/npm-args" 2>/dev/null)"
check "lockfile: renders with the installed badge" "check.svg tests.svg " "$( (cd "$TMP/out4" 2>/dev/null && printf '%s ' *) )"
finish
