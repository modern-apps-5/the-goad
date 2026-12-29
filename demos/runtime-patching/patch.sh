#!/usr/bin/env bash
# The demo: Renovate patches the music store's Python runtime, end to end.
#
#   demos/runtime-patching/patch.sh <shop context>
#
# 1. Turns renovate.yml on and runs it. Renovate finds the newer
#    TrueSource build and opens a pull request on the runtime pointer.
# 2. Waits for verify-runtime to check Broadcom's signature and
#    provenance on it.
# 3. Waits for you to approve the pull request in GitHub, as a code owner.
# 4. Runs renovate.yml again. Renovate merges its pull request.
# 5. Waits until every shop pod runs the new runtime.
#
# <shop context> is your kubectl context for the music store VKS cluster.
# Needs gh, logged in as a code owner with write access to the
# repository, kubectl, jq, yq and perl. Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SHOP_CONTEXT=${1:?usage: $0 <shop context>}
. "$here/common.sh"

before=$(pointer_at main)
echo "The shop runs $LINE $(tag_of "$before")."
echo

echo "1. Renovate looks for a patch."
gh workflow enable renovate.yml -R "$REPO"
run_workflow renovate.yml
pr=$(renovate_pr)
[[ -n $pr ]] || { echo "Renovate opened no pull request: is there a newer patch? See README.md." >&2; exit 1; }
after=$(pointer_at renovate/patch-runtime-patches)
echo "Pull request: $(gh pr view "$pr" -R "$REPO" --json url --jq .url)"
echo "It moves $LINE from $(tag_of "$before") to $(tag_of "$after")."
echo

echo "2. verify-runtime checks Broadcom's signature and provenance."
wait_push_run verify-runtime.yml "$(gh pr view "$pr" -R "$REPO" --json headRefOid --jq .headRefOid)"
gh run view -R "$REPO" "$RUN_ID" --log | grep -o "$LINE: signed.*" | head -1
echo

echo "3. Approve the pull request in GitHub: Files changed, Review changes, Approve."
approved() {
  [[ $(gh pr view "$pr" -R "$REPO" --json reviewDecision --jq .reviewDecision) == APPROVED ]]
}
wait_for "Waiting for your approval" 1800 approved
echo

echo "4. Renovate merges its pull request."
run_workflow renovate.yml
[[ $(gh pr view "$pr" -R "$REPO" --json state --jq .state) == MERGED ]] ||
  { echo "Renovate did not merge #$pr. Its run's log says why." >&2; exit 1; }
echo "Merged #$pr, as goad-renovate."
echo

echo "5. Argo CD rolls the shop."
wait_for "Waiting for every pod to run $(tag_of "$after")" 900 shop_on "$after"
pod=$(kubectl --context "$SHOP_CONTEXT" -n "$SHOP_NS" get pods -l app=music-store-1 -o name | head -1)
echo "The store's Python: $(kubectl --context "$SHOP_CONTEXT" -n "$SHOP_NS" exec "$pod" -- python -c 'import sys; print(sys.version.split()[0])')"
