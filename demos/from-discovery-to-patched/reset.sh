#!/usr/bin/env bash
# Put the lab back after "From discovery to patched".
#
#   demos/from-discovery-to-patched/reset.sh
#
# - vDefend: DETECT on users-vm-inbound if NSX_* is set (same as patch.sh off).
# - VKS: delete the example Deployment if kubectl context is set.
#
# Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

if [[ -n ${NSX_HOST:-} && -n ${NSX_USER:-} && -n ${NSX_PASSWORD:-} ]]; then
  echo "vDefend: setting users-vm-inbound to DETECT"
  "$here/../vdefend-virtual-patching/patch.sh" off
else
  echo "NSX_* not set — skip vDefend reset (run patch.sh off manually if needed)."
fi

if command -v kubectl >/dev/null 2>&1 && kubectl config current-context >/dev/null 2>&1; then
  if kubectl -n music-store get deployment php-web-app-example >/dev/null 2>&1; then
    echo "Deleting example deployment php-web-app-example in music-store"
    kubectl -n music-store delete -f "$here/manifests/php-web-app-image-volume.yaml" --ignore-not-found
  fi
fi

echo "Done."