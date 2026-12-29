#!/usr/bin/env bash
# Put the lab back after "From discovery to patched".
#
#   demos/from-discovery-to-patched/reset.sh
#
# - vDefend: DETECT on users-vm-inbound if NSX_* is set (same as patch.sh off).
# - Renovate: turn renovate.yml back on if Act 4 did not (needs gh). Its
#   next hourly run brings the shop's Python patch back.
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

if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  echo "Renovate: turning renovate.yml on"
  gh workflow enable renovate.yml -R modern-apps-5/the-goad
else
  echo "gh not logged in — skip (run: gh workflow enable renovate.yml -R modern-apps-5/the-goad)."
fi

echo "Done."