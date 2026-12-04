#!/usr/bin/env bash
# Decides whether a CI run needs the WebHare tests: code=false only when every changed file is documentation.
# Input via env: EVENT (github.event_name), BASE and HEAD (optional, default HEAD^1 and HEAD). Writes code to GITHUB_OUTPUT.
#
# A required check must still report on a pull request that only changes prose, so callers run this instead of
# skipping the workflow with paths-ignore (which leaves the check pending and the pull request blocked).
# A manual run and an empty diff count as code, and a failing diff fails, so this never skips the tests by accident.
# --no-renames lists the old path of a moved file too: code moved into docs/ must not pass as documentation.
set -euo pipefail

code=true
if [ "$EVENT" != "workflow_dispatch" ]; then
  files=$(git diff --no-renames --name-only "${BASE:-HEAD^1}" "${HEAD:-HEAD}")
  if [ -n "$files" ] && ! grep -qvE '\.md$|^docs/' <<< "$files"; then
    code=false
    echo "::notice title=Alleen documentatie::Geen WebHare-testrun nodig voor: $(tr '\n' ' ' <<< "$files")"
  fi
fi
echo "code=$code" >> "$GITHUB_OUTPUT"
