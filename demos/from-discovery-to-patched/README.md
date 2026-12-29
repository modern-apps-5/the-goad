# From discovery to patched

A role-play demo illustrating end-to-end, defense-in-depth vulnerability response across a modern VMware Cloud Foundation (VCF) estate—from initial zero-day discovery to same-day permanent remediation with zero emergency downtime.

The cast plays the six acts below, in character, while the presenter shows
the screen for each act. The story is defense in depth: threat-informed
discovery, vDefend virtual patching at the vNIC, hypervisor guardrails,
TrueSource-backed runtime updates, Salt on the VM fleet, and compensating
controls where code changes are impossible.

On the built lab today, Act 2 can reuse the live vDefend flow from
[demos/vdefend-virtual-patching](../vdefend-virtual-patching) (Apache
CVE-2021-41773 on `music-users`) while the cast narrates the PHP RCE scenario.
Act 4 is live: the music store's Python runtime, patched by Renovate.
Acts 3 and 5 include example commands marked **placeholder** until TrueSource feeds, Tanzu buildpack wiring, Salt
remediation states, and HyperArmor UI access are hooked to this demo path.

## Files in this folder

| File | What it is |
|---|---|
| `README.md` | This run-of-show: pre-flight, the six-act role-play script with the technical steps for each act, and reset. |
| `check.sh` | Pre-flight. Checks what the lab already has: shop health, Salt DNS, optional vDefend and kubectl. |
| `reset.sh` | Puts back anything this demo changed on the lab (vDefend rule, the Renovate workflow). |
| `scoreboard.sh` | Prints the closing scoreboard for Act 6. |
| `runtime-back.sh` | Before Act 4: puts the music store one Python patch back and turns Renovate off until the act. |
| `examples/blast-radius.txt` | Sample terminal output for Act 1 when a live threat-intel feed is not wired yet. |

Related demos and git you will point at:

| Resource | Use in this demo |
|---|---|
| [vdefend-virtual-patching](../vdefend-virtual-patching) | Live east-west exploit, detect, and virtual patch on `music-users`. |
| [agentic-ops-automation](../agentic-ops-automation) | Optional Act 1 screen: incident chat and agents on Tanzu Platform. |
| `terraform/security-admin/idps.tf` | IDPS policy as code; permanent virtual patch via pull request. |
| `gitops/runtimes/python.yaml` | Act 4: the platform's Python runtime pointer, which Renovate patches. |
| `salt/states/music-users/` | Today: users service release via git; **placeholder** `remediate.php_cve` state for Act 5. |

## Placeholders

These parts are not wired to the lab yet. Show them from the UI of your
environment, prepared screenshots, or by narration:

| Placeholder | Used in | Today |
|---|---|---|
| Broadcom TrueSource catalog and patched PHP artifacts | Act 3 | Not configured in this repo; use the TrueSource catalog of your environment or screenshots. |
| Tanzu Platform PHP Buildpack / Stack update | Act 3 | Not wired to a TrueSource release yet. |
| VMware HyperArmor console | Act 2 | Not configured in this repo; use your environment's VCF security console or slides. |
| Salt state `remediate.php_cve` | Act 5 | Not in git yet; run the discovery command only, or show the Salt UI. |

## Cast & Roles

| Persona | Role | Responsibilities in Demo |
| :--- | :--- | :--- |
| **Niran** | The AI Guy | Spots the emerging CVE via AI threat-intel monitoring, correlates blast radius, and tracks remediation status. |
| **Chris & Thomas** | NetSec | Own ANS / VMware vDefend Distributed IDS/IPS Virtual Patching and compensating controls for COTS apps. |
| **Ronak** | Cloud Admin | Owns VCF / ESX infrastructure, VMware HyperArmor, and Salt-based VM discovery & patching. |
| **Will** | Platform Engineering | Owns Broadcom TrueSource artifacts, Tanzu Platform, and VKS (vSphere Kubernetes Service) with K8s Image Volumes. |

## Remediation Matrix

| Workload Type | Immediate Shield | Permanent Fix | Key Mechanism |
| :--- | :--- | :--- | :--- |
| **Tanzu Custom Apps** | vDefend Virtual Patching | TrueSource + Tanzu Platform | Updated PHP Buildpack / Stack restaging (zero dev code changes) |
| **K8s Apps (VKS)** | vDefend Virtual Patching | TrueSource + K8s Image Volumes | Mount patched OCI artifact as a read-only volume (no app image rebuilds) |
| **VM-Based Apps** | vDefend Virtual Patching | Salt + TrueSource | Salt discovers vulnerable minions and automates package patching & service reloads |
| **COTS Apps** | vDefend Virtual Patching | Vendor patch (when available) | Scoped Virtual Patching remains active as a compensating control |
| **ESX Hypervisor** | VMware HyperArmor | Scheduled VCF maintenance | Host-layer virtual patching (no reboots), positive security guardrails, and ESX SSH MFA |

---

## Before the demo

### What you need

- A browser on the lab network that resolves `*.goad.gpu.set.lab`.
- For Act 1 without a live feed: `examples/blast-radius.txt` or your own
  threat-intel source.
- For Act 2 on the built lab: the same access as
  [vdefend-virtual-patching](../vdefend-virtual-patching) (`kubectl`,
  NSX Manager login, optional `NSX_*` env vars for `patch.sh`).
- For Act 4: `gh`, logged in with write access to
  `modern-apps-5/the-goad`, a VCF Automation login to Argo CD in
  namespace `platform-<suffix>`, and optionally `kubectl` on the music
  store VKS cluster (same kubeconfig steps as vdefend-virtual-patching).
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

### Put the shop one Python patch back (Act 4)

Run this at least 10 minutes before the demo:

```bash
demos/from-discovery-to-patched/runtime-back.sh
```

It turns off the workflow `renovate.yml`, and merges a pull request that
sets `python-3.14` back to its last value. Check in Argo CD that
`music-store-apps` is Synced and Healthy again.

### Pre-flight: check the lab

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
   GitHub: `gitops/runtimes/python.yaml` for Act 4.
6. Tanzu Platform or Hub, org `Goad`, for buildpack / space context.
7. VMware Salt, `https://salt.goad.gpu.set.lab`.
8. GitHub: `terraform/security-admin/idps.tf`.
9. Argo CD, Application `music-store-apps`.

---

## Run the demo

Each act gives the **Screen** cue and the cast's dialogue, then the
**technical run**: what the presenter does on the lab and why it matters.

## Act 1: Discovery & The Blast Radius

**Screen:** *Niran shares a terminal/chat window or AI monitoring dashboard showing a critical PHP RCE advisory (CVSS 9.8, active exploitation in the wild).*

* **Niran (AI Guy):** "Hey everyone, sorry to interrupt the sprint, but we have a situation. My threat-intel agent just picked up a critical PHP Remote Code Execution CVE—CVSS 9.8—and we're already seeing AI-accelerated exploit scripts hitting the wild."
* **Niran (AI Guy):** "I had the agent correlate our CMDB, container registries, and service maps to see our blast radius, and it's the classic enterprise headache. We don't just have PHP in one place—it's running in **four** different estates:
  1. Custom-developed apps on **Tanzu Platform**
  2. Containerized apps on **vSphere Kubernetes Service (VKS)**
  3. Traditional **Linux and Windows VMs**—and honestly, our CMDB is stale, so we don't even know *which* VMs are running the vulnerable version
  4. Third-party **COTS appliances** where we can't touch the code."
* **Ronak (Cloud Admin):** "Great. So if we try to kick off emergency maintenance windows across the whole datacenter right now, we're taking down production. And we all know those COTS vendors won't ship a patch for weeks."
* **Chris (NetSec):** "Take a breath—nobody is rebooting anything yet. Thomas and I can stop the bleeding across all four estates right now and buy you guys time to patch cleanly."

**Technical run** — terminal or chat (tab 1 optional).

- A critical PHP remote code execution advisory (example CVSS 9.8) with
  active exploitation. If you have no feed yet, show the sample output:

  ```bash
  cat demos/from-discovery-to-patched/examples/blast-radius.txt
  ```

- Correlated blast radius across four estates: Tanzu custom apps, VKS
  containers, VMs with unknown PHP versions, and COTS appliances.

**Why**: one CVE does not mean one patch job. Discovery must span every
place the runtime runs before anyone schedules emergency downtime.

---

## Act 2: Buying Time — vDefend Virtual Patching & HyperArmor

**Screen:** *Chris & Thomas share the **NSX / VMware vDefend** console (Distributed IDS/IPS).*

* **Chris (NetSec):** "We're jumping straight into **VMware vDefend**. First, we pull the latest signature set from the vDefend Threat Intelligence Service—our PHP RCE signature is already live."
* **Chris (NetSec):** *(Creates/enables Emergency Virtual Patching Rule in Distributed IDS/IPS)* "I'm creating a high-priority **Virtual Patching** policy targeting this exact CVE and setting it to **Detect & Prevent**."
* **Thomas (NetSec):** "Here's why this matters for our architecture: because vDefend runs distributed right at the **vNIC level**, we're not just inspecting perimeter traffic at a choke-point firewall. We're inspecting both north-south *and* east-west traffic right at the workload boundary."
* **Thomas (NetSec):** *(Clicks Publish)* "Policy is live. Every exploit payload targeting this PHP CVE is now dropped on the wire—covering our Tanzu apps, VKS pods, VMs, and COTS appliances simultaneously. Zero downtime, zero reboots."
* **Niran (AI Guy):** "Awesome—workloads are shielded at the network layer. Ronak, what if an attacker already landed on a box *before* that rule went live and tries to pivot or break out to the hypervisor?"

**Screen:** *Ronak switches to the **VCF / VMware HyperArmor** Management Console.*

* **Ronak (Cloud Admin):** "That's where **VMware HyperArmor** comes in. vDefend protects the network layer; HyperArmor gives us active defense right at the **ESX hypervisor layer**. I'm checking our cluster posture right now, and we have three guardrails active:
  1. **Hypervisor Virtual Patching:** Blocks unauthorized execution and file writes at the ESX host layer before an official patch even exists—with zero host reboots.
  2. **Positive Host Security Guardrails:** ESX runs a small, predictable set of processes. HyperArmor enforces a positive security baseline—with no agents inside guest VMs—and automatically blocks any unauthorized script or executable trying to run on the host.
  3. **ESX SSH MFA:** Even if an attacker phished or stole a root password, HyperArmor enforces a secondary TOTP MFA challenge directly in the ESX SSH login path."
* **Ronak (Cloud Admin):** "Bottom line: the network is shielded, the hypervisors are locked down, and we've officially bought ourselves the window to do real, permanent patching."

**Technical run** — tab 3, then tab 4 (**placeholder**).

**Show — vDefend** (live flow from
[vdefend-virtual-patching](../vdefend-virtual-patching))

- Threat Intelligence Service signature set includes the CVE (on the
  lab, narrate PHP RCE while you show the existing Apache signatures on
  `music-users`).
- Distributed IDS/IPS policy: emergency virtual patching rule in Detect &
  Prevent for the vulnerable workloads. On the built lab, run the live
  vDefend walk first, then switch the rule to prevent:

  ```bash
  demos/vdefend-virtual-patching/patch.sh status   # DETECT before the act
  demos/vdefend-virtual-patching/patch.sh on       # Detect & Prevent
  ```

**Show — HyperArmor (placeholder)**

- Hypervisor virtual patching, positive host guardrails, and ESX SSH MFA
  as the layer below the network control. Until HyperArmor is wired in this
  lab, use your environment's VCF security console or slides.

**Why**: virtual patching buys a patching window; hypervisor guardrails
limit breakout if an attacker was already inside.

---

## Act 3: Same-Day Custom App Patching — TrueSource + Tanzu Platform

**Screen:** *Will shares the **Broadcom TrueSource** catalog/feed, then switches to **Tanzu Platform**.*

* **Will (Platform Engineering):** "While Chris, Thomas, and Ronak locked down the network and hosts, I checked **Broadcom TrueSource**. Because Broadcom maintains hardened, continuously secured open-source distributions, a CVE-patched PHP runtime artifact is already published and verified."
* **Will (Platform Engineering):** "In the old world, I'd be opening 30 Jira tickets right now and begging app teams to update their dependencies, rebuild, and redeploy. Instead, let's knock out our custom-developed apps on **Tanzu Platform** first."
* *(Will navigates to the PHP Buildpack / Stack configuration in Tanzu Platform, updates it to the patched TrueSource release, and triggers a rolling restage.)*
* **Will (Platform Engineering):** "I just updated the platform's PHP Buildpack with the patched TrueSource release and triggered a restage. Tanzu automatically rebuilds the app droplets with the patched PHP layer and performs a zero-downtime rolling restart across instances."
* **Niran (AI Guy):** "Wait—did any developer have to touch a single line of application code?"
* **Will (Platform Engineering):** "Zero. Every custom Tanzu app is permanently patched same-day."

**Technical run** — tabs 5 and 6 (**placeholder** catalog; Tanzu UI).

- Patched PHP runtime artifact already in TrueSource (example tag
  `8.3.14-patched`). **Placeholder**: the TrueSource catalog is not wired to
  this demo yet.
- Platform engineer updates the PHP buildpack / stack to that release and
  triggers a rolling restage—no application source changes. **Placeholder**:
  the TrueSource buildpack wiring is not in this repo yet; narrate or use
  screenshots.

**Why**: platform-owned runtimes let every custom Tanzu app pick up a
vendor-hardened PHP same day, without a ticket per app team.

---

## Act 4: Decoupled K8s Patching — TrueSource + VKS Image Volumes

**Screen:** *Will shows GitHub: the music store's runtime pointer, then the pull request Renovate opens against it.*

* **Will (Platform Engineering):** "Now our containerized apps on **VKS**. Historically, patching a shared runtime in Kubernetes was painful—you had to rebuild, re-scan, and re-push a container image for every single app."
* **Will (Platform Engineering):** "Not here. Our apps never pick their runtime. Each one names a runtime line, and the platform owns one pointer in git that maps that line to a **TrueSource** image, pinned by digest. The app's own code rides along as a read-only **Kubernetes Image Volume**."
* *(Will turns the patch bot back on and runs it.)*
* **Will (Platform Engineering):** "Renovate found the patched TrueSource build and opened a pull request. It changes one line: the tag and the digest. Before anything merges, a check proves Broadcom signed this exact image and that it carries SLSA provenance."
* *(Will merges the pull request and switches to Argo CD.)*
* **Will (Platform Engineering):** "That merge was the whole rollout. Argo CD puts the new runtime under every service on the line. No app rebuilds, no CI queue, no developer tickets. Our VKS estate is officially patched."

**Technical run** — browser on GitHub and Argo CD, and a terminal
logged in with `gh`.

Before the act, run `runtime-back.sh` (see [Before the demo](#before-the-demo)),
so the shop runs one Python patch back and Renovate has a patch to bring.

1. GitHub, `gitops/runtimes/python.yaml`.

   **Show**: the line `python-3.14`, one TrueSource image pinned by digest.
   Then `gitops/music-store-apps/workloads.yaml`: every container's
   `image` is `python-3.14`, and its code is an `image` volume at `/app`.

2. Turn Renovate on and run it:

   ```bash
   gh workflow enable renovate.yml -R modern-apps-5/the-goad
   gh workflow run renovate.yml -R modern-apps-5/the-goad
   ```

   It opens the pull request "Update runtime patches" in about two
   minutes.

3. The pull request.

   **Show**: the diff, one line, tag and digest. The check
   `verify-runtime`, and its log: `python-3.14: signed by Broadcom, SLSA
   provenance verified`.

   Approve it and merge it. Outside a demo, a code owner approves it and
   Renovate merges it on its next hourly run.

4. Argo CD, Application `music-store-apps`. Click Refresh.

   **Show**: the four Deployments rolling. A pod's image is the new
   digest. No `music-store-images` run started in GitHub Actions.

   ```bash
   kubectl -n music-store get pods \
     -o custom-columns='POD:.metadata.name,RUNTIME:.status.containerStatuses[0].imageID'
   ```

**Why**: the platform owns the runtime, so one reviewed, signature-checked
commit patches every app on it. The apps' images hold only their code and
are never rebuilt for a runtime patch. In the shop's namespace an
admission policy refuses a Deployment that brings its own runtime.

---

## Act 5: VM Discovery & Patching (Plus COTS) — Salt & vDefend

**Screen:** *Ronak shares the **Salt / VCF Automation SecOps** console (or Salt CLI).*

* **Ronak (Cloud Admin):** "That takes care of Tanzu and VKS. Now let's solve the blind spot Niran called out at the start: our VM estate, where we didn't even know which VMs were running the vulnerable PHP package."
* **Ronak (Cloud Admin):** "I'm using **Salt** to run an instant, live targeted assessment across our entire VM fleet."

```bash
# Discover all minions running the vulnerable PHP package
salt '*' pkg.version php
```

* **Ronak (Cloud Admin):** *(Points to the output showing affected VMs)* "In seconds, Salt gives us ground truth—no waiting on overnight vulnerability scans. We have 14 Linux VMs running the vulnerable PHP version."
* **Ronak (Cloud Admin):** "Now I'm kicking off a Salt remediation state pointing to our patched TrueSource package repository. Salt upgrades the PHP package across all 14 minions and gracefully reloads the web services."

```bash
# Apply the patched PHP state from TrueSource repo and reload services
salt -G 'php_vulnerable:true' state.apply remediate.php_cve
```

* **Ronak (Cloud Admin):** *(Shows green/succeeded status)* "Done. All 14 VMs are patched and verified."
* **Niran (AI Guy):** "What about those legacy COTS appliances? The vendor still hasn't released a patch."
* **Chris (NetSec):** *(Switches briefly back to vDefend UI)* "We've got that covered. Now that Tanzu, VKS, and VMs are permanently patched, Thomas and I scope our **vDefend Virtual Patching** rule specifically to the COTS security group."
* **Thomas (NetSec):** "It stays active as a surgical compensating control until the vendor finally ships a fix—zero exposure, zero downtime."

**Technical run** — tab 7, then tab 3.

**Show — Salt (placeholder remediation)**

- Discovery across the fleet gives ground truth on which minions run
  vulnerable PHP. The remediation state is a **placeholder**: the state
  name is not in git yet (nothing under `salt/states/`), so run the
  discovery command only, or show the Salt UI, until it lands.

**Show — COTS**

- Tanzu, VKS, and Linux VMs are permanently patched; scope the vDefend
  virtual patching rule to the COTS security group only, as a compensating
  control until the vendor ships a fix.

**Why**: Salt closes the CMDB blind spot on VMs; vDefend stays surgical
where you cannot touch the appliance.

---

## Act 6: The Scoreboard & Closing

**Screen:** *Niran pulls up the final summary dashboard or slide.*

* **Niran (AI Guy):** "Let's look at what we just pulled off—**from discovery to patched** across four completely different workload types:
  * **Immediate Containment:** Chris and Thomas stopped the exploit on the wire with **vDefend Virtual Patching**, while Ronak confirmed our ESX hosts were locked down with **VMware HyperArmor**.
  * **Custom Apps:** Will patched every **Tanzu Platform** app with a **TrueSource** Buildpack restage—zero dev tickets.
  * **Kubernetes:** Will patched every **VKS** app with one signed **TrueSource** runtime bump, the apps' code riding along as **Kubernetes Image Volumes**—zero image rebuilds.
  * **VMs & COTS:** Ronak discovered and patched the VM blind spot with **Salt**, while **vDefend** keeps our unpatchable COTS apps protected."
* **Niran (AI Guy):** "Zero emergency outages, zero panic-patching, and full defense-in-depth from the hypervisor to the app layer. Thanks, team—and now we can actually go back to our sprint."

**Technical run** — terminal:

```bash
demos/from-discovery-to-patched/scoreboard.sh
```

**Show**

- Network and hypervisor shields up.
- Tanzu restage, VKS runtime pointer bump, Salt VM remediation.
- COTS: virtual patch until vendor patch—zero emergency outage narrative.

**Why**: discovery to patched across every workload type, with layers that
match how enterprise PHP actually sprawls.

---

## After the demo

```bash
demos/from-discovery-to-patched/reset.sh
```

- Turns vDefend `users-vm-inbound` back to Detect if you used `patch.sh on`.
- Turns `renovate.yml` back on if Act 4 did not. Renovate brings the
  shop's patch back on its next hourly run.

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
- **Act 4: Renovate opens no pull request.** `runtime-back.sh` did not
  run, or Renovate already merged the patch. The run's log names the
  updates it found. A run that fails at login means the repository
  secrets `RENOVATE_TOKEN` or `BROADCOM_REGISTRY_*` are missing or
  expired.
- **Act 4: `verify-runtime` fails.** The image is not signed with the key
  in `.github/cosign/truesource.pub`. Do not merge.
- **Act 4: Argo CD shows the old digest.** Click Refresh. The
  ApplicationSet picks up a pointer commit in about 5 minutes.
- **Act 5: `remediate.php_cve` missing.** Expected until a Salt state lands
  under `salt/states/`; run discovery commands only, or show Salt UI on
  `music-users` release workflow from `salt/README.md`.
- **HyperArmor or TrueSource UI missing.** Marked **placeholder** in this
  version; skip to the next act or use prepared screenshots.
