#!/usr/bin/env bash
# Check the lab before the runtime patching demo: setup.sh has run, so
# Renovate is off, has no open pull request, and the shop runs the
# runtime on main, synced by Argo CD. It changes nothing.
#
#   demos/runtime-patching/check.sh <shop context> <argo context>
#
# The contexts are the same as status.sh's.
# Needs gh, kubectl, jq, yq and perl. Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
SHOP_CONTEXT=${1:?usage: $0 <shop context> <argo context>}
ARGO_CONTEXT=${2:?usage: $0 <shop context> <argo context>}
. "$here/common.sh"
ok=true

"$here/status.sh" "$SHOP_CONTEXT" "$ARGO_CONTEXT" | tee "$DEMO_TMP/status"
echo

[[ $(gh api "repos/$REPO/actions/workflows/renovate.yml" --jq .state) != active ]] ||
  { ok=false; echo "renovate.yml is on: run setup.sh."; }
[[ -z $(renovate_pr) ]] ||
  { ok=false; echo "Renovate already has a pull request open: close it, then run setup.sh."; }
grep -q "$APP Synced, Healthy" "$DEMO_TMP/status" ||
  { ok=false; echo "Application $APP is not Synced and Healthy."; }
shop_on "$(pointer_at main)" ||
  { ok=false; echo "Not every shop pod runs the runtime on main yet. Wait, or click Refresh in Argo CD."; }
"$here/guardrail.sh" "$SHOP_CONTEXT" >/dev/null 2>&1 ||
  { ok=false; echo "The admission policy did not refuse a foreign runtime: run guardrail.sh."; }
code=$(curl -sk -o /dev/null -w '%{http_code}' --connect-timeout 5 https://music.goad.gpu.set.lab/ || true)
[[ $code == 200 ]] || { ok=false; echo "The store answers $code, not 200."; }

echo
$ok && echo "Ready for the demo." || { echo "Not ready."; exit 1; }
