#!/usr/bin/env bash
# Before Act 4: put the music store one Python patch back, so Renovate has
# a patch to bring in during the act.
#
#   demos/from-discovery-to-patched/runtime-back.sh
#
# Turns off the workflow renovate.yml, so its hourly run does not patch
# the shop before the act. Then sets python-3.14 in
# gitops/runtimes/python.yaml back to the last different value it had on
# main, and merges that through a pull request. Argo CD rolls the shop
# onto it in about 5 minutes. Act 4 turns renovate.yml back on.
#
# Needs gh, logged in with write access to the repository, jq, yq and perl.
# Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../lib/github.sh"

POINTER=gitops/runtimes/python.yaml
LINE=python-3.14

value_at() {
  gh api "repos/$REPO/contents/$POINTER?ref=$1" --jq .content | base64 -d |
    yq ".data.\"$LINE\""
}

current=$(main_file "$POINTER" | yq ".data.\"$LINE\"")
previous=
for sha in $(gh api "repos/$REPO/commits?sha=main&path=$POINTER&per_page=50" --jq '.[].sha'); do
  value=$(value_at "$sha")
  if [[ -n $value && $value != null && $value != "$current" ]]; then
    previous=$value
    break
  fi
done
[[ -n $previous ]] || { echo "$LINE has had no other value on main." >&2; exit 1; }

echo "Now:  $current"
echo "Back: $previous"

gh workflow disable renovate.yml -R "$REPO" 2>/dev/null || true
echo "renovate.yml turned off until Act 4."

branch=demo/runtime-back-$(date +%Y%m%d%H%M%S)
new_branch "$branch"
# The values reach perl through the environment, so the @ in a digest is
# not read as a perl array.
export CURRENT=$current PREVIOUS=$previous
edit_file "$branch" "$POINTER" 's|\Q$ENV{CURRENT}\E|$ENV{PREVIOUS}|' \
  "Demo: $LINE one patch back" || { delete_branch "$branch"; exit 1; }
merge_branch "$branch" "Demo: $LINE one patch back" \
  "Sets up Act 4 of demos/from-discovery-to-patched. Renovate brings the patch back during the act."
echo "Merged as $MERGE_SHA. Argo CD rolls the shop in about 5 minutes."
