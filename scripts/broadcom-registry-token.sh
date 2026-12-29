#!/usr/bin/env bash
# Renew the Broadcom registry token in GitHub. It expires every 2 days.
#
#   scripts/broadcom-registry-token.sh           store the token
#   scripts/broadcom-registry-token.sh --apply   and give it to Harbor
#
# It asks for the username and the token, and tests them against Broadcom's
# registry. If they work, it stores them as BROADCOM_REGISTRY_USERNAME and
# BROADCOM_REGISTRY_TOKEN in both places that hold them:
#
#   - the repository's secrets, for renovate.yml and verify-runtime.yml
#   - the lab environment's secrets, for cloud-admin.yml
#
# Harbor's proxy cache holds the login too, and gets it from the cloud
# admin's Terraform. --apply starts cloud-admin.yml on main with apply
# ticked. That applies everything pending in the cloud admin's roots, not
# only the token.
#
# The token is never printed, written to disk or put in a command line.
#
# Needs curl, jq, and gh, logged in with access to the repository's secrets.
set -euo pipefail

REPO=${REPO:-modern-apps-5/the-goad}
REGISTRY=tanzu-platform-content.packages.broadcom.com
IMAGE=containers/photon-5/python

apply=false
case "${1:-}" in
  "") ;;
  --apply) apply=true ;;
  *) echo "usage: $0 [--apply]" >&2; exit 2 ;;
esac

read -rp "Broadcom registry username: " username
read -rsp "Broadcom registry token: " token
echo
[[ -n $username && -n $token ]] || { echo "Both are needed. Nothing changed." >&2; exit 1; }

# A value inside double quotes in a curl config file.
quoted() {
  local value=${1//\\/\\\\}
  printf '%s' "${value//\"/\\\"}"
}

# The login gets a pull token, and the pull token must read the runtime's tags.
bearer=$(printf 'user = "%s:%s"\n' "$(quoted "$username")" "$(quoted "$token")" |
  curl -fsS --config - \
    "https://$REGISTRY/artifactory/api/docker/tanzu-platform-content/v2/token?service=$REGISTRY&scope=repository:$IMAGE:pull" |
  jq -er '.token // .access_token') ||
  { echo "Broadcom refused the login. Nothing changed." >&2; exit 1; }
printf 'header = "Authorization: Bearer %s"\n' "$bearer" |
  curl -fsS --config - -o /dev/null "https://$REGISTRY/v2/$IMAGE/tags/list" ||
  { echo "The login works but cannot read $IMAGE. Nothing changed." >&2; exit 1; }
echo "Broadcom accepts the token."

printf '%s' "$username" | gh secret set BROADCOM_REGISTRY_USERNAME --repo "$REPO"
printf '%s' "$token" | gh secret set BROADCOM_REGISTRY_TOKEN --repo "$REPO"
printf '%s' "$username" | gh secret set BROADCOM_REGISTRY_USERNAME --repo "$REPO" --env lab
printf '%s' "$token" | gh secret set BROADCOM_REGISTRY_TOKEN --repo "$REPO" --env lab

if $apply; then
  gh workflow run cloud-admin.yml --repo "$REPO" --ref main -f apply=true
  echo "Started cloud-admin.yml. Harbor has the token when it finishes."
else
  echo "Harbor still has the old token. To give it the new one, run:"
  echo "  gh workflow run cloud-admin.yml --repo $REPO --ref main -f apply=true"
fi
