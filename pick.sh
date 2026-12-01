#!/usr/bin/env bash
# Resolves the WebHare image for one server (or "all") from the versions file next to this script.
# Input via env: SERVER, OVERRIDE (optional), VERSIONS_FILE (optional, for tests). Writes image and images to GITHUB_OUTPUT.
set -euo pipefail

file=${VERSIONS_FILE:-$(dirname "$0")/versions}

if [ -n "${OVERRIDE:-}" ]; then
  images=$OVERRIDE
  why="handmatig opgegeven"
elif [ "$SERVER" = all ]; then
  images=$(awk '!/^#/ && NF == 2 { print $2 }' "$file" | sort -u)
  why="elke versie die een productieserver draait"
else
  images=$(awk -v server="$SERVER" '!/^#/ && $1 == server { print $2 }' "$file")
  why="volgt server $SERVER"
fi

if [ -z "$images" ]; then
  echo "::error title=WebHare-versie::No WebHare image for server \"$SERVER\" in tech42-bv/webhare-ci/versions"
  exit 1
fi

json=$(printf '%s\n' "$images" | awk 'BEGIN { printf "[" } { printf "%s\"%s\"", (NR > 1 ? "," : ""), $0 } END { print "]" }')
tags=$(printf '%s\n' "$images" | sed 's/.*://' | paste -sd, -)

echo "::notice title=WebHare-versie::CI test op $tags ($why, bron: tech42-bv/webhare-ci/versions)."
{
  echo "image=$(printf '%s\n' "$images" | head -n 1)"
  echo "images=$json"
} >> "$GITHUB_OUTPUT"
