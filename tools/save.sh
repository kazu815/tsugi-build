#!/bin/bash
# save.sh: seals what there is so far and puts it on the branch `out` of the repository.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -n "${TOKEN:-}" ] || exit 0
# One at a time.
for i in $(seq 40); do mkdir build/saving 2>/dev/null && break; sleep 3; done; trap 'rmdir build/saving 2>/dev/null' EXIT
rm -rf build/sealed; tools/seal.sh build/sealed
(cd build/sealed; echo "$GITHUB_RUN_ID" > run.txt; git init -q -b out; git add -A
git -c user.name=github-actions -c user.email=github-actions@users.noreply.github.com commit -qm "Run $GITHUB_RUN_ID"
perl -e 'alarm 120; exec @ARGV' git push -qf "https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY" "out:out-${PART:-a}" || echo "not saved this time")
