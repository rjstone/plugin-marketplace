#!/usr/bin/env bash
# Compares npm's latest version of a package with the MCP Registry's listing of the server and says
# whether to publish: a release newer than the registry's (or no listing yet) whose package.json
# carries the matching mcpName. A pre-release `latest` or a missing mcpName is a notice, not a failure.
# Env: MCP_NAME (the server's registry name), NPM_PACKAGE, GITHUB_OUTPUT, RUNNER_TEMP.
# Writes publish=true|false and, when publishing, version=X.Y.Z to GITHUB_OUTPUT.
set -euo pipefail
export LC_ALL=C
echo "publish=false" >> "$GITHUB_OUTPUT"
# Remote values are printed only after they match a narrow pattern, so a crafted value can't
# start a workflow command (a newline followed by ::...::) or reach the outputs.
release_re='^[0-9]+\.[0-9]+\.[0-9]+$'
prerelease_re='^[0-9]+\.[0-9]+\.[0-9]+-[0-9A-Za-z.-]+$'
npm_file="$RUNNER_TEMP/npm.json"
npm_status=$(curl -sS --max-time 20 -o "$npm_file" -w '%{http_code}' \
  "https://registry.npmjs.org/$NPM_PACKAGE/latest")
case "$npm_status" in
  200) ;;
  404)
    # The input name is the caller's own, so it is safe to print.
    echo "::notice::$NPM_PACKAGE is not on npm yet; nothing to list"
    exit 0 ;;
  *) echo "::error::npm answered HTTP $npm_status"; exit 1 ;;
esac
npm_json=$(<"$npm_file")
npm_version=$(jq -r '.version // empty' <<<"$npm_json")
npm_mcp_name=$(jq -r '.mcpName // empty' <<<"$npm_json")
if [[ "$npm_version" =~ $prerelease_re ]]; then
  echo "::notice::npm latest is a pre-release ($npm_version); the registry lists releases only"
  exit 0
fi
if ! [[ "$npm_version" =~ $release_re ]]; then
  echo "::error::npm latest version is not X.Y.Z (value not shown)"
  exit 1
fi
if [ "$npm_mcp_name" != "$MCP_NAME" ]; then
  shown="(not shown)"
  [[ "$npm_mcp_name" =~ ^[A-Za-z0-9._/-]{0,100}$ ]] && shown="'$npm_mcp_name'"
  echo "::notice::npm latest $npm_version has no matching mcpName (got $shown); nothing to list until a release carries it"
  exit 0
fi
encoded_name=${MCP_NAME//\//%2F}
registry_json="$RUNNER_TEMP/registry.json"
status=$(curl -sS --max-time 20 -o "$registry_json" -w '%{http_code}' \
  "https://registry.modelcontextprotocol.io/v0.1/servers/$encoded_name/versions/latest")
case "$status" in
  200) registry_version=$(jq -r '.server.version // empty' "$registry_json") ;;
  404) registry_version="" ;;
  *) echo "::error::registry answered HTTP $status"; exit 1 ;;
esac
if [ -n "$registry_version" ] && ! [[ "$registry_version" =~ $release_re || "$registry_version" =~ $prerelease_re ]]; then
  echo "::error::registry's latest version is not a semver version (value not shown)"
  exit 1
fi
# npm's latest is a release here. It is newer than a registry release when sort -V ranks it
# higher; against a registry pre-release, compare with its X.Y.Z core instead (sort -V would
# rank 0.3.0-rc1 above 0.3.0), so the release of that same version is listed too.
highest() { printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1; }
newer=false
if [ -z "$registry_version" ]; then
  newer=true
elif [[ "$registry_version" =~ $prerelease_re ]]; then
  if [ "$(highest "${registry_version%%-*}" "$npm_version")" = "$npm_version" ]; then newer=true; fi
elif [ "$(highest "$registry_version" "$npm_version")" != "$registry_version" ]; then
  newer=true
fi
if [ "$newer" = false ]; then
  echo "::notice::in sync: registry has ${registry_version}, npm latest is $npm_version"
  exit 0
fi
echo "::notice::publishing $npm_version to the registry (registry has '${registry_version:-nothing}')"
echo "publish=true" >> "$GITHUB_OUTPUT"
echo "version=$npm_version" >> "$GITHUB_OUTPUT"
