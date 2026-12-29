#!/usr/bin/env bash
# Where the runtime patching demo stands: the runtime on main, Renovate's
# workflow and pull request, Argo CD's Application, and the shop's pods.
#
#   demos/runtime-patching/status.sh <shop context> <argo context> [watch]
#
#   demos/runtime-patching/status.sh \
#     music-store goad:platform-9pq9n:default-project watch
#
# <shop context> is your kubectl context for the music store VKS cluster,
# and <argo context> your vcf context for the Supervisor Namespace
# platform-<suffix>, where Argo CD runs. README.md says how to make them.
# "watch" prints the state again every 15 seconds, until Ctrl-C.
#
# Needs gh, kubectl, jq, yq and perl. Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SHOP_CONTEXT=${1:?usage: $0 <shop context> <argo context> [watch]}
ARGO_CONTEXT=${2:?usage: $0 <shop context> <argo context> [watch]}
WATCH=${3:-}
. "$here/common.sh"

ARGO_NS=$(context_namespace "$ARGO_CONTEXT")
[[ -n $ARGO_NS ]] || { echo "The argo context must point at a namespace: see README.md" >&2; exit 2; }

show() {
  local pr
  echo "On main:   $LINE $(tag_of "$(pointer_at main)")"
  echo "Renovate:  workflow $(gh api "repos/$REPO/actions/workflows/renovate.yml" --jq .state)"
  pr=$(renovate_pr)
  if [[ -n $pr ]]; then
    gh pr view "$pr" -R "$REPO" --json number,reviewDecision,statusCheckRollup --jq \
      '"           pull request #\(.number), check \([.statusCheckRollup[] | .conclusion // .state // "PENDING"] | join(",") | if . == "" then "not started" else . end), review \(.reviewDecision // "none")"'
    echo "           it brings $LINE $(tag_of "$(pointer_at "renovate/patch-runtime-patches")")"
  else
    echo "           no open pull request"
  fi
  kubectl --context "$ARGO_CONTEXT" -n "$ARGO_NS" get application "$APP" -o json |
    jq -r '"Argo CD:   \(.metadata.name) \(.status.sync.status), \(.status.health.status), at \(.status.sync.revision[0:7])"'
  echo "Shop:"
  kubectl --context "$SHOP_CONTEXT" -n "$SHOP_NS" get pods -o json |
    jq -r '.items[] | select(.metadata.labels["goad/runtime-line"] != null)
      | (.spec.containers[0].image | split("@")[0] | split(":") | last) as $tag
      | "  \(.metadata.name)  \($tag)  \(if (.status.containerStatuses[0].ready // false) then "ready" else "not ready" end)"'
}

if [[ $WATCH == watch ]]; then
  while :; do
    date +%T
    show
    echo
    sleep 15
  done
else
  show
fi
