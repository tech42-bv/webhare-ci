#!/usr/bin/env bash
# Resolves the WebHare image for one server (or "all") from the versions file next to this script. Without SERVER the
# server follows from servers.production in the .ci-flows.json of the checked-out module; "branches" in Deep Thought's
# workplace/ci.py (o42 webhare ci-test) makes the same choice, so change both together.
# Input via env: SERVER, OVERRIDE and VERSIONS_FILE (for tests), all optional. Writes image and images to GITHUB_OUTPUT.
set -euo pipefail

file=${VERSIONS_FILE:-$(dirname "$0")/versions}
flows=${GITHUB_WORKSPACE:-.}/.ci-flows.json

fail() {
  echo "::error title=WebHare-versie::$1"
  exit 1
}

# The address in servers.production, empty when the module names none. Anything malformed is an error, as in
# push-gate.py of local-ci: it must never look like "no production server".
production_address() {
  [ -f "$flows" ] || return 0
  # -s, because jq accepts an empty file as no input at all
  jq -rs 'if length != 1 or (.[0] | type) != "object" then error("no object") else .[0] end
    | if has("servers") then .servers else {} end
    | if type != "object" then error("servers is no object") else . end
    | if has("production") | not then ""
      elif (.production | type) == "string" and (.production | test("\\S")) then .production
      else error("servers.production is no address") end' "$flows"
}

# The server whose address in versions has the same host name.
server_at() {
  awk -v address="$1" '
    function host(url) { url = tolower(url); sub(/^https?:\/\//, "", url); sub(/\/.*/, "", url); return url }
    !/^#/ && NF >= 3 && host($3) == host(address) { print $1; exit }' "$file"
}

if [ -n "${OVERRIDE:-}" ]; then
  images=$OVERRIDE
  why="handmatig opgegeven"
elif [ "${SERVER:-}" = all ]; then
  images=$(awk '!/^#/ && NF >= 2 { print $2 }' "$file" | sort -u)
  why="elke versie die een productieserver draait"
else
  server=${SERVER:-}
  why="server $server uit de workflow"
  if [ -z "$server" ]; then
    address=$(production_address) || fail "servers.production in .ci-flows.json is not readable"
    if [ -n "$address" ]; then
      server=$(server_at "$address")
      [ -n "$server" ] || fail "No server with address \"$address\" (servers.production in .ci-flows.json) in tech42-bv/webhare-ci/versions"
      why="server $server, uit servers.production in .ci-flows.json"
    else
      server=cms
      why="server cms, want .ci-flows.json noemt geen servers.production"
    fi
  fi
  images=$(awk -v server="$server" '!/^#/ && $1 == server { print $2 }' "$file")
fi
[ -n "$images" ] || fail "No WebHare image for server \"${server:-all}\" in tech42-bv/webhare-ci/versions"

json=$(printf '%s\n' "$images" | awk 'BEGIN { printf "[" } { printf "%s\"%s\"", (NR > 1 ? "," : ""), $0 } END { print "]" }')
tags=$(printf '%s\n' "$images" | sed 's/.*://' | paste -sd, -)

echo "::notice title=WebHare-versie::CI test op $tags ($why, bron: tech42-bv/webhare-ci/versions)."
{
  echo "image=$(printf '%s\n' "$images" | head -n 1)"
  echo "images=$json"
} >> "$GITHUB_OUTPUT"
