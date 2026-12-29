#!/usr/bin/env bash
# Put the lab back after the runtime patching demo: turn renovate.yml on,
# if patch.sh did not get that far.
#
#   demos/runtime-patching/reset.sh
#
# The shop then gets the newest patch the normal way: Renovate opens a
# pull request within the hour, a code owner approves it, and Renovate
# merges it. If one is open already, this prints it.
#
# Needs gh and jq. Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SHOP_CONTEXT=unused
. "$here/common.sh"

gh workflow enable renovate.yml -R "$REPO"
echo "renovate.yml is on."
pr=$(renovate_pr)
if [[ -n $pr ]]; then
  echo "Approve Renovate's open pull request to patch the shop: $(gh pr view "$pr" -R "$REPO" --json url --jq .url)"
fi
