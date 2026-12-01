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
cms      docker.io/webhare/platform:release-6-2
cms2     docker.io/webhare/platform:release-6-2
looping  docker.io/webhare/platform:release-6-1
EOF

# pick <server> <override> <versions file>: prints what pick.sh wrote to GITHUB_OUTPUT
pick() {
  local out rc
  out=$(mktemp)
  SERVER=$1 OVERRIDE=$2 VERSIONS_FILE=$3 GITHUB_OUTPUT=$out bash pick.sh > /dev/null 2>&1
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

pick cm "" "$fixture" > /dev/null
check "a server name prefix does not match" 1 $?

# The real file: every line is "<server> <image>" and resolves.
bad=$(grep -v '^#' versions | grep -v '^$' | grep -vcE '^[a-z0-9]+ +docker\.io/webhare/platform:[a-z0-9.-]+$')
check "versions has only well-formed lines" 0 "$bad"
for server in cms cms2 looping; do
  pick "$server" "" versions > /dev/null
  check "versions has a line for $server" 0 $?
done

rm -f "$fixture"
exit $fail
