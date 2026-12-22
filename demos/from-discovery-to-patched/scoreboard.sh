#!/usr/bin/env bash
# Closing scoreboard for Act 6 of "From discovery to patched".
#
#   demos/from-discovery-to-patched/scoreboard.sh
set -euo pipefail

cat <<'EOF'
From discovery to patched — scoreboard
================================================

Shields       Network + host shields
              vDefend virtual patching at the vNIC (exploit dropped on the wire)
              HyperArmor hypervisor guardrails (no guest agents, no host reboot)

Same day      Tanzu Platform custom apps
              TrueSource-hardened PHP buildpack → rolling restage, zero app code edits

Same day      VKS container apps
              Signed TrueSource runtime pointer bump → every app, code as Image Volume, no rebuild

Same day      VM fleet
              Salt discovery (pkg.version) + remediate state → patched minions

Until vendor  COTS appliances
              vDefend compensating control scoped to COTS security group only

Outcome       Zero emergency maintenance window narrative; defense in depth
              from discovery through permanent patch and surgical compensate.
EOF