#!/usr/bin/env bash
# Run: bash test.sh
set -uo pipefail
cd "$(dirname "$0")"

fail=0
check() {
  if [ "$2" = "$3" ]; then echo "✅ $1"; else echo "❌ $1: expected \"$2\", got \"$3\""; fail=1; fi
}

# Fixture with a known answer, so the test does not compare the real file with itself.
fixture=$(mktemp)
cat > "$fixture" <<'EOF'
# comment
cms      docker.io/webhare/platform:release-6-2  https://cms.example.net/
cms2     docker.io/webhare/platform:release-6-2  https://cms2.example.net/
looping  docker.io/webhare/platform:release-6-1  https://looping.example.net/
EOF
workspace=$(mktemp -d)

# pick <server> <override> <versions file>: prints what pick.sh wrote to GITHUB_OUTPUT
pick() {
  local out rc
  out=$(mktemp)
  SERVER=$1 OVERRIDE=$2 VERSIONS_FILE=$3 GITHUB_WORKSPACE=$workspace GITHUB_OUTPUT=$out bash pick.sh > /dev/null 2>&1
  rc=$?
  cat "$out"
  rm -f "$out"
  return $rc
}

check "cms follows its own line" \
  'image=docker.io/webhare/platform:release-6-2
images=["docker.io/webhare/platform:release-6-2"]' "$(pick cms "" "$fixture")"

check "looping follows its own line" \
  'image=docker.io/webhare/platform:release-6-1
images=["docker.io/webhare/platform:release-6-1"]' "$(pick looping "" "$fixture")"

check "all returns every distinct image once" \
  'image=docker.io/webhare/platform:release-6-1
images=["docker.io/webhare/platform:release-6-1","docker.io/webhare/platform:release-6-2"]' "$(pick all "" "$fixture")"

check "an explicit image wins over the lookup" \
  'image=docker.io/webhare/platform:release-6-3
images=["docker.io/webhare/platform:release-6-3"]' "$(pick cms docker.io/webhare/platform:release-6-3 "$fixture")"

pick kemari "" "$fixture" > /dev/null
check "an unknown server fails" 1 $?

pick all "" /dev/null > /dev/null
check "all fails without any line" 1 $?

pick cm "" "$fixture" > /dev/null
check "a server name prefix does not match" 1 $?

# follow <json>: what pick.sh chooses for a module without a server, whose .ci-flows.json holds this
follow() {
  printf '%s' "$1" > "$workspace/.ci-flows.json"
  pick "" "" "$fixture"
}
on61='image=docker.io/webhare/platform:release-6-1
images=["docker.io/webhare/platform:release-6-1"]'
on62='image=docker.io/webhare/platform:release-6-2
images=["docker.io/webhare/platform:release-6-2"]'

check "without a server the production address decides" "$on61" "$(follow '{"servers": {"production": "https://looping.example.net/"}}')"
check "an address compares by host name" "$on61" "$(follow '{"servers": {"production": "Looping.example.net"}}')"
check "a module without a production server follows cms" "$on62" "$(follow '{"servers": {"test": "https://looping.example.net/"}}')"
follow '{"servers": {"production": "https://looping.example.net/"}}' > /dev/null
check "an explicit server wins over the production address" "$on62" "$(pick cms "" "$fixture")"
for broken in '{"servers": {"production": "https://other.example.net/"}}' '{"servers": {"production": "https://example.net/"}}' \
  '{"servers": {"production": ""}}' '{"servers": {"production": 1}}' '{"servers": "cms"}' '[]' '{' ''; do
  result=$(follow "$broken")
  check "\"$broken\" fails without an image" "1:" "$?:$result"
done
rm "$workspace/.ci-flows.json"
check "a module without .ci-flows.json follows cms" "$on62" "$(pick "" "" "$fixture")"

# The real file: every line is "<server> <image> <address>" and resolves.
bad=$(grep -v '^#' versions | grep -v '^$' | grep -vcE '^[a-z0-9]+ +docker\.io/webhare/platform:[a-z0-9.-]+ +https://[a-z0-9.-]+/$')
check "versions has only well-formed lines" 0 "$bad"
for server in cms cms2 looping; do
  pick "$server" "" versions > /dev/null
  check "versions has a line for $server" 0 $?
done

# The address as the modules write it in their .ci-flows.json; two lines with one address would make the choice arbitrary.
for address in https://cms.webwerf.nl/ https://cms2.webwerf.nl/ https://backend-webhare-monitoring.wijverkopenuwautowel.nl/; do
  check "versions has one line for $address" 1 "$(awk -v address="$address" '!/^#/ && $3 == address { n++ } END { print n + 0 }' versions)"
done

rm -rf "$fixture" "$workspace"

# changes/changes.sh against a throwaway repository with one commit per case.
repo=$(mktemp -d)
script=$PWD/changes/changes.sh
git -C "$repo" init -q
commit() { git -C "$repo" -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m "$1"; git -C "$repo" rev-parse HEAD; }
mkdir -p "$repo/lib" "$repo/docs"
echo code > "$repo/lib/a.ts"; echo text > "$repo/README.md"; echo text > "$repo/docs/notes.md"
git -C "$repo" add -A; base=$(commit base)
echo more >> "$repo/README.md"; echo more >> "$repo/docs/notes.md"; echo slides > "$repo/docs/talk.html"
git -C "$repo" add -A; docs=$(commit docs)
echo more >> "$repo/lib/a.ts"; echo more >> "$repo/README.md"
git -C "$repo" add -A; mixed=$(commit mixed)
git -C "$repo" mv lib/a.ts docs/a.ts; moved=$(commit moved)
empty=$(commit empty)

# changes <event> <base> <head>: prints what changes.sh wrote to GITHUB_OUTPUT
changes() {
  local out rc
  out=$(mktemp)
  (cd "$repo" && EVENT=$1 BASE=$2 HEAD=$3 GITHUB_OUTPUT=$out bash "$script" > /dev/null 2>&1)
  rc=$?
  cat "$out"
  rm -f "$out"
  return $rc
}

check "markdown and docs/ only skip the tests" "code=false" "$(changes pull_request "$base" "$docs")"
check "the push after such a merge skips them too" "code=false" "$(changes push "$base" "$docs")"
check "code next to markdown runs the tests" "code=true" "$(changes pull_request "$docs" "$mixed")"
check "code moved into docs/ runs the tests" "code=true" "$(changes pull_request "$mixed" "$moved")"
check "an empty diff runs the tests" "code=true" "$(changes pull_request "$moved" "$empty")"
check "a manual run always runs the tests" "code=true" "$(changes workflow_dispatch "$base" "$docs")"
changes pull_request nonexistent "$docs" > /dev/null
check "a failing diff fails" 1 $(( $? != 0 ))

# A push holds every commit since github.event.before, not only the last one: code and then a README commit
echo more >> "$repo/README.md"; git -C "$repo" add -A; readme=$(commit readme)
pushed() {
  local out
  out=$(mktemp)
  (cd "$repo" && EVENT=push BEFORE=$1 GITHUB_OUTPUT=$out bash "$script" > /dev/null 2>&1)
  cat "$out"
  rm -f "$out"
}
check "a push of code and then markdown runs the tests" "code=true" "$(pushed "$docs")"
check "a push of only markdown commits skips them" "code=false" "$(pushed "$empty")"
check "a new branch (no before) runs the tests" "code=true" "$(pushed 0000000000000000000000000000000000000000)"

rm -rf "$repo"
exit $fail
