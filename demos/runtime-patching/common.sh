# Shared by the runtime patching demo's scripts. Sourced, not run.
#
# Needs gh, logged in with write access to the repository, kubectl, jq,
# yq and perl. Prints no secret.

. "$(dirname "${BASH_SOURCE[0]}")/../lib/github.sh"

POINTER=gitops/runtimes/python.yaml
LINE=python-3.14
SHOP_NS=music-store
APP=music-store-apps

# The line's image on main, or at a commit.
pointer_at() {
  gh api "repos/$REPO/contents/$POINTER?ref=${1:-main}" --jq .content | base64 -d |
    yq ".data.\"$LINE\""
}

# The tag of an image reference: python:<tag>@sha256:...
tag_of() {
  local ref=${1%@*}
  echo "${ref##*:}"
}

# Renovate's open pull request on the pointer: number, or nothing.
renovate_pr() {
  gh pr list -R "$REPO" --state open --head renovate/patch-runtime-patches \
    --json number --jq '.[0].number // ""'
}

# Succeeds when every shop pod is ready on the given runtime image.
shop_on() {
  local image=$1 pods
  pods=$(kubectl --context "$SHOP_CONTEXT" -n "$SHOP_NS" get pods -o json |
    jq -r --arg image "$image" '
      [.items[] | select(.metadata.deletionTimestamp == null)
       | select(.metadata.labels["goad/runtime-line"] != null)]
      | if length == 0 then "none"
        elif all(.spec.containers[0].image == $image and (.status.containerStatuses[0].ready // false))
        then "yes" else "no" end')
  [[ $pods == yes ]]
}
