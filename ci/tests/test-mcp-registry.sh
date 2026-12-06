#!/usr/bin/env bash
# Tests for scripts/mcp-registry-check.sh (compare npm's latest with the MCP Registry's) and
# scripts/mcp-registry-prepare.sh (check the tag's package.json and set the versions in server.json).
# Run from the repo root (tests/run.sh does). A fake curl first on PATH serves fixture files, so
# there is no network.
set -euo pipefail
# shellcheck source=/dev/null
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

CHECK="$PWD/scripts/mcp-registry-check.sh"
PREPARE="$PWD/scripts/mcp-registry-prepare.sh"
NAME=io.github.example/demo

# A fake curl: each URL is appended to $FIX/urls. The npm URL writes $FIX/npm.json to the -o file and
# prints $FIX/npm.status; the registry URL does the same with registry.json and registry.status (the
# -w '%{http_code}' output).
mkdir -p "$TMP/bin" "$TMP/fix" "$TMP/run"
cat > "$TMP/bin/curl" <<'FAKE'
#!/usr/bin/env bash
out=""
url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift ;;
    http*) url="$1" ;;
  esac
  shift
done
echo "$url" >> "$FIX/urls"
case "$url" in
  https://registry.npmjs.org/*)
    cp "$FIX/npm.json" "$out"
    cat "$FIX/npm.status" ;;
  https://registry.modelcontextprotocol.io/*)
    [ -f "$FIX/registry.json" ] && cp "$FIX/registry.json" "$out" || : > "$out"
    cat "$FIX/registry.status" ;;
  *) echo "unexpected url $url" >&2; exit 1 ;;
esac
FAKE
chmod +x "$TMP/bin/curl"

# check NPM_JSON REGISTRY_STATUS REGISTRY_JSON [NPM_STATUS]: run mcp-registry-check.sh. Prints
# "<exit> | <stdout> | <GITHUB_OUTPUT with newlines as ;>".
check_run() {
  printf '%s' "$1" > "$TMP/fix/npm.json"
  printf '%s' "${4:-200}" > "$TMP/fix/npm.status"
  rm -f "$TMP/fix/urls"
  printf '%s' "$2" > "$TMP/fix/registry.status"
  if [ -n "${3:-}" ]; then printf '%s' "$3" > "$TMP/fix/registry.json"; else rm -f "$TMP/fix/registry.json"; fi
  : > "$TMP/gh_output"
  local out status=0
  out=$(FIX="$TMP/fix" PATH="$TMP/bin:$PATH" MCP_NAME="$NAME" NPM_PACKAGE=demo-mcp \
    GITHUB_OUTPUT="$TMP/gh_output" RUNNER_TEMP="$TMP/run" bash "$CHECK" 2>&1) || status=$?
  echo "$status | $out | $(tr '\n' ';' < "$TMP/gh_output")"
}

npm() { printf '{"version":"%s","mcpName":"%s"}' "$1" "${2:-$NAME}"; }
reg() { printf '{"server":{"version":"%s"}}' "$1"; }

check "in sync: no publish" \
  "0 | ::notice::in sync: registry has 0.3.0, npm latest is 0.3.0 | publish=false;" \
  "$(check_run "$(npm 0.3.0)" 200 "$(reg 0.3.0)")"
check "registry 404 publishes" \
  "0 | ::notice::publishing 0.3.0 to the registry (registry has 'nothing') | publish=false;publish=true;version=0.3.0;" \
  "$(check_run "$(npm 0.3.0)" 404)"
check "npm newer publishes" \
  "0 | ::notice::publishing 0.3.1 to the registry (registry has '0.3.0') | publish=false;publish=true;version=0.3.1;" \
  "$(check_run "$(npm 0.3.1)" 200 "$(reg 0.3.0)")"
check "npm pre-release latest: notice, no publish" \
  "0 | ::notice::npm latest is a pre-release (0.4.0-rc1); the registry lists releases only | publish=false;" \
  "$(check_run "$(npm 0.4.0-rc1)" 200 "$(reg 0.3.0)")"
check "mcpName mismatch: notice, no publish" \
  "0 | ::notice::npm latest 0.3.0 has no matching mcpName (got 'io.github.other/x'); nothing to list until a release carries it | publish=false;" \
  "$(check_run "$(npm 0.3.0 io.github.other/x)" 200 "$(reg 0.3.0)")"
check "odd mcpName value is not shown" \
  "0 | ::notice::npm latest 0.3.0 has no matching mcpName (got (not shown)); nothing to list until a release carries it | publish=false;" \
  "$(check_run "$(npm 0.3.0 'bad name!')" 200 "$(reg 0.3.0)")"
check "npm version with a newline: error, value not shown" \
  "1 | ::error::npm latest version is not X.Y.Z (value not shown) | publish=false;" \
  "$(check_run '{"version":"0.3.0\n::error::x","mcpName":"'"$NAME"'"}' 200 "$(reg 0.3.0)")"
check "registry 0.3.0-rc1 vs npm 0.3.0 publishes" \
  "0 | ::notice::publishing 0.3.0 to the registry (registry has '0.3.0-rc1') | publish=false;publish=true;version=0.3.0;" \
  "$(check_run "$(npm 0.3.0)" 200 "$(reg 0.3.0-rc1)")"
check "registry HTTP 500 fails" \
  "1 | ::error::registry answered HTTP 500 | publish=false;" \
  "$(check_run "$(npm 0.3.0)" 500)"

check "npm 404: notice, no publish" \
  "0 | ::notice::demo-mcp is not on npm yet; nothing to list | publish=false;" \
  "$(check_run '{"error":"Not found"}' 200 '' 404)"
check "npm 500 fails" \
  "1 | ::error::npm answered HTTP 500 | publish=false;" \
  "$(check_run '' 200 '' 500)"
check_run "$(npm 0.3.0)" 200 "$(reg 0.3.0)" > /dev/null
check "requests the npm and registry URLs" \
  "https://registry.npmjs.org/demo-mcp/latest https://registry.modelcontextprotocol.io/v0.1/servers/io.github.example%2Fdemo/versions/latest" \
  "$(tr '\n' ' ' < "$TMP/fix/urls" | sed 's/ $//')"

# prepare_run PKG_JSON SERVER_JSON [EXPECTED]: run mcp-registry-prepare.sh in a fresh dir with
# PACKAGE_DIR=pkg and SERVER_JSON=srv/server.json. Prints "<exit> | <last output line>".
prepare_run() {
  local d="$TMP/prep" out status=0
  rm -rf "$d"
  mkdir -p "$d/pkg" "$d/srv"
  printf '%s' "$1" > "$d/pkg/package.json"
  printf '%s' "$2" > "$d/srv/server.json"
  out=$(cd "$d" && EXPECTED_VERSION="${3:-0.3.0}" MCP_NAME="$NAME" PACKAGE_DIR=pkg SERVER_JSON=srv/server.json \
    bash "$PREPARE" 2>&1) || status=$?
  echo "$status | $(echo "$out" | tail -n 1)"
}

pkg() { printf '{"version":"%s","mcpName":"%s"}' "${1:-0.3.0}" "${2:-$NAME}"; }
srv() { printf '{"name":"%s","version":"0.1.0","packages":[{"version":"0.1.0"},{"version":"0.2.0"}]}' "${1:-$NAME}"; }

check "prepare: matching tag and names passes" "0 | " "$(prepare_run "$(pkg)" "$(srv)")"
check "prepare: version mismatch fails" \
  "1 | ::error::pkg/package.json at tag v0.3.0 has another version" "$(prepare_run "$(pkg 0.2.9)" "$(srv)")"
check "prepare: package mcpName mismatch fails" \
  "1 | ::error::pkg/package.json's mcpName or srv/server.json's name at the tag is not $NAME" \
  "$(prepare_run "$(pkg 0.3.0 io.github.other/x)" "$(srv)")"
check "prepare: server name mismatch fails" \
  "1 | ::error::pkg/package.json's mcpName or srv/server.json's name at the tag is not $NAME" \
  "$(prepare_run "$(pkg)" "$(srv io.github.other/x)")"
prepare_run "$(pkg)" "$(srv)" > /dev/null
check "prepare: sets every version in SERVER_JSON" "0.3.0 0.3.0 0.3.0" \
  "$(jq -r '[.version, .packages[0].version, .packages[1].version] | join(" ")' "$TMP/prep/srv/server.json")"
check "prepare: leaves no temp file behind" "server.json" "$(ls "$TMP/prep/srv")"

finish
