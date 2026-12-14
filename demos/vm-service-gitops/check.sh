#!/usr/bin/env bash
# Check the lab before the VM Service GitOps demo: users-vm.yaml on main
# is at its start, Argo CD's Application music-store is Synced and
# Healthy, music-users is PoweredOn with its class applied, it has no
# snapshot, and the users service answers.
#
#   demos/vm-service-gitops/check.sh <store context> <argo context>
#
# The contexts are the same as status.sh's. It changes nothing.
#
# Needs gh, kubectl, jq, perl and curl. Prints no secret and no address.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

STORE_CONTEXT=${1:?usage: $0 <store context> <argo context>}
ARGO_CONTEXT=${2:?usage: $0 <store context> <argo context>}

CLASS=best-effort-small

status=$(mktemp)
trap 'rm -f "$status"' EXIT
"$here/status.sh" "$STORE_CONTEXT" "$ARGO_CONTEXT" | tee "$status"
echo

ok=true
grep -q "^On main: .* className $CLASS;" "$status" ||
  { ok=false; echo "users-vm.yaml on main is not at className $CLASS: run reset.sh."; }
grep -q 'music-store Synced, Healthy' "$status" ||
  { ok=false; echo "Application music-store is not Synced and Healthy."; }
grep -q 'sync running since' "$status" &&
  { ok=false; echo "Argo CD has a sync running: the pull request in step 2 would wait for it. See Troubleshooting in README.md."; }
grep -q "^VM: .* PoweredOn, class $CLASS wanted, $CLASS applied$" "$status" ||
  { ok=false; echo "music-users is not PoweredOn at $CLASS with nothing waiting: run reset.sh."; }
grep -q '^Snapshots: *0$' "$status" ||
  { ok=false; echo "music-users has snapshots left from a run: run reset.sh."; }
grep -q '/health ok$' "$status" ||
  { ok=false; echo "The users service does not answer on /health from here. Are you on the lab network?"; }

$ok && echo "Ready for the demo." || { echo "Not ready."; exit 1; }
