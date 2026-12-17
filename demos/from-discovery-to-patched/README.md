# From discovery to patched

A fifteen-minute team walk from a critical PHP runtime advisory through
same-day protection and permanent fixes across Tanzu Platform, VKS, VMs,
and vendor COTS you cannot patch yet. The story is defense in depth:
threat-informed discovery, vDefend virtual patching at the vNIC,
hypervisor guardrails, TrueSource-backed runtime updates, Salt on the VM
fleet, and compensating controls where code changes are impossible.

On the built lab today, Act 2 can reuse the live vDefend flow from
[demos/vdefend-virtual-patching](../vdefend-virtual-patching) (Apache
CVE-2021-41773 on `music-users`) while you narrate the PHP RCE scenario.
Acts 3, 4, and 5 include example manifests and commands marked
**placeholder** until TrueSource feeds, Tanzu buildpack wiring, Salt
remediation states, and HyperArmor UI access are hooked to this demo path.

| File | What it is |
|---|---|
| `check.sh` | Checks what the lab already has: shop health, Salt DNS, optional vDefend and kubectl. |
| `reset.sh` | Puts back anything this demo changed on the lab (vDefend rule, example VKS manifest). |
| `scoreboard.sh` | Prints the closing scoreboard for Act 6. |
| `manifests/php-web-app-image-volume.yaml` | Example VKS Deployment using a Kubernetes Image Volume for a patched PHP OCI artifact (**placeholder** image tags). |
| `examples/blast-radius.txt` | Sample terminal output for Act 1 when a live threat-intel feed is not wired yet. |

Related demos and git you will point at:

| Resource | Use in this demo |
|---|---|
| [vdefend-virtual-patching](../vdefend-virtual-patching) | Live east-west exploit, detect, and virtual patch on `music-users`. |
| [agentic-ops-automation](../agentic-ops-automation) | Optional Act 1 screen: incident chat and agents on Tanzu Platform. |
| `terraform/security-admin/idps.tf` | IDPS policy as code; permanent virtual patch via pull request. |
| `salt/states/music-users/` | Today: users service release via git; **placeholder** `remediate.php_cve` state for Act 5. |

## Steps

| Time | Step | Screen |
|---|---|---|
| 0:00 | 1. Discovery and blast radius | Terminal or chat; optional threat dashboard |
| 2:00 | 2. Buy time: vDefend and HyperArmor | NSX Manager; VCF / HyperArmor (**placeholder** UI) |
| 5:30 | 3. Tanzu apps: TrueSource buildpack | TrueSource catalog (**placeholder**); Tanzu Platform |
| 8:30 | 4. VKS apps: Image Volumes | Terminal, `kubectl` on the music store cluster |
| 11:30 | 5. VMs and COTS: Salt and vDefend | Salt UI or CLI; NSX Manager |
| 14:30 | 6. Scoreboard | Terminal or slide |

## Before the demo

### What you need

- A browser on the lab network that resolves `*.goad.gpu.set.lab`.
- For Act 1 without a live feed: `examples/blast-radius.txt` or your own
  threat-intel source.
- For Act 2 on the built lab: the same access as
  [vdefend-virtual-patching](../vdefend-virtual-patching) (`kubectl`,
  NSX Manager login, optional `NSX_*` env vars for `patch.sh`).
- For Act 4: `kubectl` on the music store VKS cluster (same kubeconfig
  steps as vdefend-virtual-patching).
- For Act 5: login to VMware Salt at `https://salt.goad.gpu.set.lab`
  (**placeholder** remediation state) or `salt` CLI from a jump host on
  the lab network.
- For Acts 3 and HyperArmor: **placeholder** — catalog URL, buildpack
  admin, and HyperArmor console access your environment must provide;
  this repo does not configure them yet.

### Get kubectl on the music store cluster

1. Make a vcf context for org `goad`, if you have none:

   ```bash
   vcf context create goad --endpoint https://auto.gpu.set.lab --type cci \
     --tenant-name goad --api-token <your API token>
   ```

2. Use the music store namespace context and fetch kubeconfig:

   ```bash
   vcf context list | grep ':music-store-'
   vcf context use goad:music-store-<suffix>:default-project
   vcf cluster kubeconfig get music-store
   kubectl config use-context <the context it added>
   ```

### Set the NSX login (Acts 2, 5, and reset)

Same as vdefend-virtual-patching:

```bash
export NSX_HOST=nsx01.gpu.set.lab NSX_USER=<your NSX user>
read -rs NSX_PASSWORD && export NSX_PASSWORD
```

### Check the lab

```bash
demos/from-discovery-to-patched/check.sh
```

Ends with `Ready for the demo.` when the shop answers, Salt resolves, and
(optionally) vDefend reports `DETECT` on `users-vm-inbound`.

### Browser tabs

1. Optional: incident chat from agentic ops,
   `https://incident-response-agent.apps.goad.gpu.set.lab/`.
2. VCF Automation, org `goad`, Supervisor Namespaces, `music-store-<suffix>`.
3. NSX Manager, project `goad`, Security, IDS/IPS & Malware Prevention.
4. **Placeholder**: VCF / VMware HyperArmor posture view.
5. **Placeholder**: Broadcom TrueSource catalog for PHP runtime.
6. Tanzu Platform or Hub, org `Goad`, for buildpack / space context.
7. VMware Salt, `https://salt.goad.gpu.set.lab`.
8. GitHub: `terraform/security-admin/idps.tf` and
   `demos/from-discovery-to-patched/manifests/php-web-app-image-volume.yaml`.

## Run the demo

### 1. Discovery and blast radius (0:00)

Terminal or chat (tab 1 optional).

**Show**

- A critical PHP remote code execution advisory (example CVSS 9.8) with
  active exploitation. If you have no feed yet:

  ```bash
  demos/from-discovery-to-patched/examples/blast-radius.txt
  ```

- Correlated blast radius across four estates: Tanzu custom apps, VKS
  containers, VMs with unknown PHP versions, and COTS appliances.

**Why**: one CVE does not mean one patch job. Discovery must span every
place the runtime runs before anyone schedules emergency downtime.

### 2. Buy time: vDefend and HyperArmor (2:00)

Tab 3, then tab 4 (**placeholder**).

**Show — vDefend**

- Threat Intelligence Service signature set includes the CVE (on the
  lab, narrate PHP RCE while you show the existing Apache signatures on
  `music-users`).
- Distributed IDS/IPS policy: emergency virtual patching rule in Detect &
  Prevent for the vulnerable workloads (live: run
  `demos/vdefend-virtual-patching/patch.sh on` after the detect walk).

**Say**: Traffic is inspected at every vNIC—north-south and east-west—not
only at a perimeter choke point. Exploit payloads drop on the wire with
zero reboots.

**Show — HyperArmor (placeholder)**

- Hypervisor virtual patching, positive host guardrails, and ESX SSH MFA
  as the layer below the network control. Until HyperArmor is wired in this
  lab, use your environment's VCF security console or slides.

**Why**: virtual patching buys a patching window; hypervisor guardrails
limit breakout if an attacker was already inside.

### 3. Tanzu apps: TrueSource buildpack (5:30)

Tabs 5 and 6 (**placeholder** catalog; Tanzu UI).

**Show**

- Patched PHP runtime artifact already in TrueSource (example tag
  `8.3.14-patched`).
- Platform engineer updates the PHP buildpack / stack to that release and
  triggers a rolling restage—no application source changes.

**Why**: platform-owned runtimes let every custom Tanzu app pick up a
vendor-hardened PHP same day, without a ticket per app team.

### 4. VKS apps: Image Volumes (8:30)

Terminal with kubeconfig on the music store cluster.

**Show**

- `manifests/php-web-app-image-volume.yaml`: app image stays on
  `storefront:2.4`; patched runtime mounts read-only via
  `volumes[].image.reference` (**placeholder** registry host).

  ```bash
  # Example only — adjust namespace and image tags for your lab
  kubectl apply -f demos/from-discovery-to-patched/manifests/php-web-app-image-volume.yaml
  kubectl -n music-store rollout status deployment/php-web-app-example --timeout=120s
  ```

**Why**: Kubernetes Image Volumes decouple shared runtime patches from
per-app image rebuilds and CI queues.

### 5. VMs and COTS: Salt and vDefend (11:30)

Tab 7, then tab 3.

**Show — Salt (placeholder remediation)**

- Discovery across the fleet (example commands; state name not in git
  yet):

  ```bash
  salt '*' pkg.version php
  salt -G 'php_vulnerable:true' state.apply remediate.php_cve
  ```

- Ground truth on which minions run vulnerable PHP, then coordinated
  package upgrade and service reload from a TrueSource-backed repo.

**Show — COTS**

- Tanzu, VKS, and Linux VMs are permanently patched; scope the vDefend
  virtual patching rule to the COTS security group only, as a compensating
  control until the vendor ships a fix.

**Why**: Salt closes the CMDB blind spot on VMs; vDefend stays surgical
where you cannot touch the appliance.

### 6. Scoreboard (14:30)

Terminal.

```bash
demos/from-discovery-to-patched/scoreboard.sh
```

**Show**

- Minutes 0–5: network and hypervisor shields up.
- Same day: Tanzu restage, VKS image volume bump, Salt VM remediation.
- COTS: virtual patch until vendor patch—zero emergency outage narrative.

**Why**: discovery to patched in one afternoon, with layers that match
how enterprise PHP actually sprawls.

## After the demo

```bash
demos/from-discovery-to-patched/reset.sh
```

- Turns vDefend `users-vm-inbound` back to Detect if you used `patch.sh on`.
- Deletes the example Deployment if you applied the Image Volume manifest.

Check:

```bash
demos/from-discovery-to-patched/check.sh
demos/vdefend-virtual-patching/patch.sh status   # DETECT, when NSX_* set
```

## Troubleshooting

- **`check.sh`: shop or Salt fails.** Confirm DNS for `music.goad.gpu.set.lab`
  and `salt.goad.gpu.set.lab` from the presenter network.
- **Act 2: no IDPS events.** Same as
  [vdefend-virtual-patching](../vdefend-virtual-patching): IDPS enabled on
  the cluster, group `music-users` matches the VM label.
- **Act 4: Image Volume not supported.** Image Volumes need a VKS /
  Kubernetes version that supports `volume.image` on the cluster; use the
  manifest as a slide-only backup.
- **Act 5: `remediate.php_cve` missing.** Expected until a Salt state lands
  under `salt/states/`; run discovery commands only, or show Salt UI on
  `music-users` release workflow from `salt/README.md`.
- **HyperArmor or TrueSource UI missing.** Marked **placeholder** in this
  version; skip to the next act or use prepared screenshots.