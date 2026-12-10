#!/usr/bin/env bash
# Put the lab back after the VM Service GitOps demo: music-users back to
# best-effort-small, the same way the demo changed it, and its snapshots
# gone.
#
#   demos/vm-service-gitops/reset.sh <store context> <argo context>
#
# The contexts are the same as status.sh's: README.md says how to make
# them.
#
# If users-vm.yaml on main is not at best-effort-small, it opens one pull
# request that puts it back, merges it, asks Argo CD to refresh, and waits
# for Argo CD to apply it. VM Service applies a class only at a power
# cycle, so if the class the VM runs with is not the one it wants, it
# powers the VM off and on. That took the store's admin login away for
# under a minute in rehearsal; the storefront stays up. Then it deletes music-users's snapshots and
# waits for the users service. What is already back is left alone, so it
# can run again after a failure.
#
# Needs gh, kubectl, jq, perl and curl. Prints no secret and no address.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../lib/github.sh"

STORE_CONTEXT=${1:?usage: $0 <store context> <argo context>}
ARGO_CONTEXT=${2:?usage: $0 <store context> <argo context>}
STORE_NS=$(context_namespace "$STORE_CONTEXT")
ARGO_NS=$(context_namespace "$ARGO_CONTEXT")
[[ -n $STORE_NS && -n $ARGO_NS ]] || { echo "Both contexts must point at a namespace: see README.md" >&2; exit 2; }

VM=music-users
SERVICE=users-service
FILE=gitops/music-store/users-vm.yaml
CLASS=best-effort-small

store() { kubectl --context "$STORE_CONTEXT" -n "$STORE_NS" "$@"; }
vm_field() { store get virtualmachine "$VM" -o jsonpath="$1"; }

# 1. main
branch=demo-vm-service-reset-$(date +%Y%m%d%H%M%S)
new_branch "$branch"
if edit_file "$branch" "$FILE" \
  "s/(kind: VirtualMachine\\n.*?className: )\\S+/\${1}$CLASS/s" \
  "Put music-users back to $CLASS"; then
  merge_branch "$branch" "VM Service demo: put the lab back" \
    "After the VM Service GitOps demo: music-users back to className $CLASS. Opened by demos/vm-service-gitops/reset.sh."
else
  rc=$?
  delete_branch "$branch"
  ((rc == 3)) || exit "$rc"
  echo "main is already at className $CLASS."
fi

# 2. Argo CD polls git, in this lab less often than every six minutes, so
# ask it to look now. A sync still running from an earlier self-heal holds
# the new commit back until its hooks finish.
kubectl --context "$ARGO_CONTEXT" -n "$ARGO_NS" annotate application music-store \
  argocd.argoproj.io/refresh=normal --overwrite >/dev/null
wanted_back() { [[ $(vm_field '{.spec.className}') == "$CLASS" ]]; }
wait_for "Argo CD: $VM wants $CLASS" 600 wanted_back || {
  echo "Argo CD did not apply main. If status.sh says a sync is running, see Troubleshooting in README.md, then run reset.sh again." >&2
  exit 1
}

# 3. The class applies only at a power cycle.
if [[ $(vm_field '{.status.class.name}') != "$CLASS" ]]; then
  echo "$VM runs with $(vm_field '{.status.class.name}'): power cycling it to apply $CLASS."
  store patch virtualmachine "$VM" --type merge -p '{"spec":{"powerState":"PoweredOff"}}' >/dev/null
  # Argo CD's self-heal powers it on again within seconds, so the VM can
  # be off for less time than one poll. Either is the power cycle: seen
  # off, or already on again at the new class.
  power_cycled() {
    [[ $(vm_field '{.status.powerState}') == PoweredOff ||
      $(vm_field '{.status.class.name}') == "$CLASS" ]]
  }
  wait_for "$VM: power cycled" 120 power_cycled ||
    echo "$VM did not power off yet; waiting for it at $CLASS below."
fi
# users-vm.yaml says PoweredOn. Argo CD's self-heal may have put it back
# already; this does the same if it has not.
if [[ $(vm_field '{.spec.powerState}') != PoweredOn ]]; then
  store patch virtualmachine "$VM" --type merge -p '{"spec":{"powerState":"PoweredOn"}}' >/dev/null
fi
class_applied() {
  [[ $(vm_field '{.status.powerState}') == PoweredOn &&
    $(vm_field '{.status.class.name}') == "$CLASS" ]]
}
# When vSphere refuses a power on, VM Service does not try again for many
# minutes. A change to an annotation makes it reconcile, and try again.
retry_power_on() {
  store annotate virtualmachine "$VM" "demos.goad/power-retry=$(date +%s)" --overwrite >/dev/null
}
if ! wait_for "$VM: PoweredOn at $CLASS" 240 class_applied; then
  store get events --field-selector "involvedObject.name=$VM,type=Warning" \
    -o jsonpath='{range .items[*]}{.message}{"\n"}{end}' | tail -1
  echo "Asking VM Service to try the power on again."
  retry_power_on
  wait_for "$VM: PoweredOn at $CLASS" 600 class_applied
fi
store annotate virtualmachine "$VM" demos.goad/power-retry- >/dev/null 2>&1 || true

# 4. Snapshots the demo took.
snapshots=$(store get virtualmachinesnapshots -o json |
  jq -r --arg vm "$VM" '.items[] | select(.spec.vmName == $vm) | .metadata.name')
if [[ -n $snapshots ]]; then
  for s in $snapshots; do
    store delete virtualmachinesnapshot "$s" --wait=true >/dev/null
    echo "Deleted snapshot $s."
  done
else
  echo "$VM has no snapshot."
fi

# 5. The users service, from this machine.
users_ok() {
  local ip
  ip=$(store get virtualmachineservice "$SERVICE" -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
  [[ -n $ip ]] && curl -s -m 5 "http://$ip:5003/health" | jq -e '.status == "ok"'
}
wait_for "Users service: /health ok" 300 users_ok

# 6. The sync of the reset's commit runs music-store's hooks for a few
# minutes after the VM is back. check.sh is not ready until it ends.
argo_idle() {
  [[ $(kubectl --context "$ARGO_CONTEXT" -n "$ARGO_NS" get application music-store \
    -o jsonpath='{.status.operationState.phase}') != Running ]]
}
wait_for "Argo CD: sync finished" 900 argo_idle

echo "The lab is back at the start."
