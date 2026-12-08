#!/usr/bin/env bash
# Where the VM Service GitOps demo stands: music-users's class and
# cloud-init instance on main, Argo CD's Application music-store, the VM
# as VM Service sees it, its snapshots, and the users service's /health.
#
#   demos/vm-service-gitops/status.sh <store context> <argo context> [watch]
#
#   demos/vm-service-gitops/status.sh \
#     goad:music-store-8q8l6:default-project goad:platform-9pq9n:default-project watch
#
# <store context> is your vcf context for the Supervisor Namespace
# music-store-<suffix>, where the VM runs, and <argo context> the one for
# platform-<suffix>, where Argo CD runs. README.md says how to make them.
# "watch" prints the state again every 10 seconds, until Ctrl-C.
#
# Needs gh, kubectl, jq, perl and curl. Prints no secret and no address.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../lib/github.sh"

STORE_CONTEXT=${1:?usage: $0 <store context> <argo context> [watch]}
ARGO_CONTEXT=${2:?usage: $0 <store context> <argo context> [watch]}
WATCH=${3:-}

STORE_NS=$(context_namespace "$STORE_CONTEXT")
ARGO_NS=$(context_namespace "$ARGO_CONTEXT")
[[ -n $STORE_NS && -n $ARGO_NS ]] || { echo "Both contexts must point at a namespace: see README.md" >&2; exit 2; }

VM=music-users
SERVICE=users-service
FILE=gitops/music-store/users-vm.yaml

store() { kubectl --context "$STORE_CONTEXT" -n "$STORE_NS" "$@"; }

# The users service's /health through its load balancer, from this
# machine. Prints ok or down, never the address.
users_health() {
  local ip
  ip=$(store get virtualmachineservice "$SERVICE" -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null) || true
  [[ -n $ip ]] || { echo "no load balancer address"; return; }
  curl -s -m 5 "http://$ip:5003/health" | jq -e '.status == "ok"' >/dev/null 2>&1 && echo ok || echo down
}

show() {
  main_file "$FILE" |
    VM=$VM perl -0ne '
      $c = $1 if /kind: VirtualMachine\n.*?className: (\S+)/s;
      $i = $1 if /instanceID: (\S+)/;
      print "On main:      $ENV{VM} className $c; cloud-init instanceID $i\n"'

  # A sync that is still running holds back every newer commit. A self-heal
  # sync runs the Application's Sync hooks too, such as catalog-init, so it
  # can take minutes, and waits for good on a hook that cannot finish.
  kubectl --context "$ARGO_CONTEXT" -n "$ARGO_NS" get application music-store -o json |
    jq -r '"Argo CD:      music-store \(.status.sync.status), \(.status.health.status), at \(.status.sync.revision[0:7])"
      + (if .status.operationState.phase == "Running"
         then " (sync running since \(.status.operationState.startedAt): \(.status.operationState.message))"
         else "" end)'

  store get virtualmachine "$VM" -o json | jq -r '
    (.status.conditions // []) as $c
    | ($c | map(select(.type == "VirtualMachineClassConfigurationSynced")) | first // {}) as $s
    | "VM:           \(.metadata.name) \(.status.powerState // "unknown"), class \(.spec.className) wanted, \(.status.class.name // "none") applied"
      + (if $s.status == "False" then " (waits for a power cycle: \($s.reason))" else "" end)'

  store get virtualmachinesnapshots -o json |
    jq -r --arg vm "$VM" '[.items[] | select(.spec.vmName == $vm)]
      | "Snapshots:    \(length)" + (if length > 0 then ": " + (map(.metadata.name) | join(", ")) else "" end)'

  echo "Users:        /health $(users_health)"
}

if [[ $WATCH == watch ]]; then
  while :; do
    date +%T
    show
    echo
    sleep 10
  done
else
  show
fi
