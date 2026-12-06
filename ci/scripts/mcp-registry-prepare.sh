#!/usr/bin/env bash
# Checks the tagged package.json against the version the check job found and the registry name, then
# sets the versions in the server.json from it. Run in a checkout of the tag.
# Env: EXPECTED_VERSION, MCP_NAME, PACKAGE_DIR (holds package.json), SERVER_JSON (path, edited in place).
set -euo pipefail
: "${EXPECTED_VERSION:?}" "${MCP_NAME:?}" "${PACKAGE_DIR:?}" "${SERVER_JSON:?}"

version=$(jq -r .version "$PACKAGE_DIR/package.json")
if [ "$version" != "$EXPECTED_VERSION" ]; then
  echo "::error::$PACKAGE_DIR/package.json at tag v$EXPECTED_VERSION has another version"
  exit 1
fi
mcp_name=$(jq -r '.mcpName // empty' "$PACKAGE_DIR/package.json")
server_name=$(jq -r '.name // empty' "$SERVER_JSON")
if [ "$mcp_name" != "$MCP_NAME" ] || [ "$server_name" != "$MCP_NAME" ]; then
  echo "::error::$PACKAGE_DIR/package.json's mcpName or $SERVER_JSON's name at the tag is not $MCP_NAME"
  exit 1
fi
jq --arg v "$version" '.version = $v | .packages[].version = $v' "$SERVER_JSON" > "$SERVER_JSON.tmp"
mv "$SERVER_JSON.tmp" "$SERVER_JSON"
