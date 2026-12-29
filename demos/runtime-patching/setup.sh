#!/usr/bin/env bash
# Before the demo: put the music store one Python patch back, so Renovate
# has a patch to bring during the demo.
#
#   demos/runtime-patching/setup.sh <shop context>
#
# Turns off the workflow renovate.yml, so its hourly run does not open the
# demo's pull request early. Then sets python-3.14 in
# gitops/runtimes/python.yaml back to the last tag it had on main before
# this one, through a pull request. It waits for verify-runtime to pass on
# that pull request, merges it with your admin bypass of the main ruleset,
# and waits until every shop pod runs that runtime, about 5 minutes.
#
# <shop context> is your kubectl context for the music store VKS cluster.
# Needs gh, logged in as a maintainer or admin of the repository, kubectl,
# jq, yq and perl. Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SHOP_CONTEXT=${1:?usage: $0 <shop context>}
. "$here/common.sh"

current=$(pointer_at main)
previous=
for sha in $(gh api "repos/$REPO/commits?sha=main&path=$POINTER&per_page=50" --jq '.[].sha'); do
  value=$(pointer_at "$sha")
  if [[ -n $value && $value != null && $(tag_of "$value") != "$(tag_of "$current")" ]]; then
    previous=$value
    break
  fi
done
[[ -n $previous ]] || { echo "$LINE has had no other tag on main." >&2; exit 1; }

echo "Now:  $LINE $(tag_of "$current")"
echo "Back: $LINE $(tag_of "$previous")"

gh workflow disable renovate.yml -R "$REPO"
echo "renovate.yml is off until patch.sh."

branch=demo/runtime-back-$(date +%Y%m%d%H%M%S)
new_branch "$branch"
# The values reach perl through the environment, so the @ in a digest is
# not read as a perl array.
export CURRENT=$current PREVIOUS=$previous
edit_file "$branch" "$POINTER" 's|\Q$ENV{CURRENT}\E|$ENV{PREVIOUS}|' \
  "Demo: $LINE one patch back" || { delete_branch "$branch"; exit 1; }
url=$(gh pr create -R "$REPO" --base main --head "$branch" \
  --title "Demo: $LINE one patch back" \
  --body "Sets up demos/runtime-patching. Renovate brings the patch back during the demo.")
echo "Pull request: $url"

# verify-runtime proves the older image is Broadcom's too.
wait_push_run verify-runtime.yml "$(gh api "repos/$REPO/git/ref/heads/$branch" --jq .object.sha)"
gh pr merge -R "$REPO" "$url" --merge --admin --delete-branch >/dev/null
echo "Merged."

wait_for "Waiting for Argo CD to roll the shop onto $(tag_of "$previous")" 900 shop_on "$previous"
