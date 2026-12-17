#!/usr/bin/env bash
# Check the lab before "From discovery to patched".
#
#   demos/from-discovery-to-patched/check.sh
#
# Verifies pieces that already exist on the built lab. Acts that still use
# placeholder UIs (HyperArmor, TrueSource catalog, Salt php_cve state) are
# called out but do not fail the check.
#
# Needs curl and dig. Optional: NSX_* for vDefend status via patch.sh.
# Prints no secret.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ok=true

say() { printf '%s\n' "$*"; }

say "Music store HTTPS health:"
if curl -sS -o /dev/null -w '  HTTP %{http_code}\n' --connect-timeout 5 \
  https://music.goad.gpu.set.lab/; then
  :
else
  ok=false
  say "  unreachable — check lab DNS and the shop deployment."
fi
say

say "Salt master DNS:"
if dig +short salt.goad.gpu.set.lab A | grep -q .; then
  dig +short salt.goad.gpu.set.lab A | sed 's/^/  /'
else
  ok=false
  say "  no A record — Salt may not be deployed in this org."
fi
say

if command -v kubectl >/dev/null 2>&1; then
  if kubectl config current-context >/dev/null 2>&1; then
    say "kubectl context: $(kubectl config current-context)"
    kubectl get ns music-store -o name 2>/dev/null | sed 's/^/  /' || {
      ok=false
      say "  namespace music-store not visible — set kubeconfig like vdefend-virtual-patching."
    }
  else
    say "kubectl: no current context (optional until Act 4)."
  fi
else
  say "kubectl: not installed (optional until Act 4)."
fi
say

if [[ -n ${NSX_HOST:-} && -n ${NSX_USER:-} && -n ${NSX_PASSWORD:-} ]]; then
  say "vDefend rule (via vdefend-virtual-patching/patch.sh status):"
  "$here/../vdefend-virtual-patching/patch.sh" status || ok=false
else
  say "NSX_* not set — skip vDefend status (set before Act 2 if you use patch.sh)."
fi
say

say "Placeholders for v1 (wire when your environment has them):"
say "  - TrueSource PHP patched OCI tag for Tanzu buildpack and Image Volume"
say "  - HyperArmor console in VCF"
say "  - Salt state remediate.php_cve under salt/states/"
say

if $ok; then
  say "Ready for the demo."
else
  say "Not ready."
  exit 1
fi