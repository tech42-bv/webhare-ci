#!/usr/bin/env bash
# Decides whether a CI run needs the WebHare tests: code=false only when every changed file is documentation.
# Input via env: EVENT (github.event_name), BEFORE (github.event.before, for a push), BASE and HEAD (optional, for
# tests; default the first parent and HEAD). Writes code to GITHUB_OUTPUT.
#
# A required check must still report on a pull request that only changes prose, so callers run this instead of
# skipping the workflow with paths-ignore (which leaves the check pending and the pull request blocked).
# A manual run, a new branch, an unknown push base and an empty diff count as code, and a failing diff fails, so
# this never skips the tests by accident.
# --no-renames lists the old path of a moved file too: code moved into docs/ must not pass as documentation.
set -euo pipefail

code() {
  echo "code=$1" >> "$GITHUB_OUTPUT"
  exit 0
}

[ "$EVENT" = "workflow_dispatch" ] && code true

base=${BASE:-HEAD^1}
if [ "$EVENT" = "push" ] && [ -z "${BASE:-}" ]; then
  # A push can hold several commits: compare with the branch before the push, not only with the last commit's parent
  [[ "${BEFORE:-}" =~ ^0*$ ]] && code true
  if ! git cat-file -e "$BEFORE^{commit}" 2> /dev/null && ! git fetch --quiet --no-tags --depth=1 origin "$BEFORE" 2> /dev/null; then
    echo "::notice title=Testrun::Vorige stand $BEFORE niet op te halen, dus de tests draaien"
    code true
  fi
  base=$BEFORE
fi

files=$(git diff --no-renames --name-only "$base" "${HEAD:-HEAD}")
if [ -n "$files" ] && ! grep -qvE '\.md$|^docs/' <<< "$files"; then
  echo "::notice title=Alleen documentatie::Geen WebHare-testrun nodig voor: $(tr '\n' ' ' <<< "$files")"
  code false
fi
code true
