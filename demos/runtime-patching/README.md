# Runtime patching: one signed commit patches every app

A ten-minute demo of the platform patching the runtime under every app.
The music store's four services run the platform's Python, a TrueSource
image from Tanzu Hub, and carry only their own code. Renovate finds a
newer TrueSource build, a check proves Broadcom signed it, a code owner
approves, and Argo CD rolls all four services onto it. No app is rebuilt
and no developer changes anything.

The point: the platform engineer owns the runtime the way Cloud Foundry
owns the stack. A runtime patch is one reviewed line in git, the same for
every app on the line.

This demo changes `main`: `setup.sh` merges one pull request and Renovate
merges a second.

## Steps

| Time | Step | Screen |
|---|---|---|
| 0:00 | 1. The shop on VKS | VCF Automation, then Argo CD, `music-store-apps` |
| 1:00 | 2. The runtime pointer | GitHub, `gitops/runtimes/python.yaml` |
| 1:40 | 3. Apps cannot bring their own | Terminal, `guardrail.sh` |
| 2:20 | 4. Renovate finds a patch | Terminal, `patch.sh`; GitHub, the pull request |
| 4:00 | 5. The signature check | GitHub, the check `verify-runtime` |
| 5:00 | 6. Approve | GitHub, the pull request |
| 5:30 | 7. Renovate merges, Argo CD rolls | Argo CD, `music-store-apps` |
| 9:00 | 8. Patched | Terminal; the shop |

Renovate takes about two minutes a run, and Argo CD about five to pick up
the merge. Steps 5 and 7 fill that time.

## Before the demo

### What you need

- A browser on the lab network that resolves `*.goad.gpu.set.lab`.
- GitHub: a code owner of `modern-apps-5/the-goad`, with the Maintain or
  Admin role. `setup.sh` merges its pull request with the admin bypass of
  the `main` ruleset.
- A VCF Automation user in org `goad`, in the group
  `ans-platform-engineer@set.lab`.
- For the scripts: `gh`, logged in with that GitHub access, the `vcf`
  CLI, `kubectl`, `jq`, `yq` and `perl`.
- A Broadcom registry token less than 2 days old. The token expires
  every 2 days, and the demo fails without it. Renew it on demo day, or
  the day before, in all three places:
  - the repo secrets `BROADCOM_REGISTRY_USERNAME` and
    `BROADCOM_REGISTRY_TOKEN`. Renovate uses them to find the patch
    and `verify-runtime` uses them to check the signature.
  - the same secrets in the `lab` environment.
  - Harbor's proxy cache login. Run the cloud-admin Terraform apply
    after you update the `lab` secrets. Without it, pods cannot pull a
    build Harbor has not cached.

### Make your contexts

The scripts read the shop's pods from the music store VKS cluster, and
Argo CD's Application from the Supervisor Namespace `platform-<suffix>`.

1. Make a vcf context for the org, with an API token you made in VCF
   Automation:

   ```bash
   vcf context create goad --endpoint https://auto.gpu.set.lab --type cci \
     --tenant-name goad --api-token <your API token>
   vcf context list | grep -e ':music-store-' -e ':platform-'
   ```

   Pick `platform-<suffix>`, not `platform-tools-<suffix>`.

2. Get the music store cluster's kubeconfig:

   ```bash
   vcf context use goad:music-store-<suffix>:default-project
   vcf cluster kubeconfig get music-store
   ```

3. Name the two contexts:

   ```bash
   SHOP_CONTEXT=<the context step 2 added>
   ARGO_CONTEXT=goad:platform-<suffix>:default-project
   ```

   If the session expires, `vcf context refresh goad`.

### Put the shop one patch back

At least 15 minutes before the demo:

```bash
demos/runtime-patching/setup.sh "$SHOP_CONTEXT"
```

It turns off the workflow `renovate.yml`, then merges a pull request that
sets `python-3.14` back to its previous TrueSource build, after
`verify-runtime` passes on it. It ends when every shop pod runs that
build, about 5 minutes later.

### Check the lab

```bash
demos/runtime-patching/check.sh "$SHOP_CONTEXT" "$ARGO_CONTEXT"
```

It ends with `Ready for the demo.`:

```
On main:   python-3.14 3.14.10-photon-5-r1
Renovate:  workflow disabled_manually
           no open pull request
Argo CD:   music-store-apps Synced, Healthy, at 1a2b3c4
Shop:
  cart-service-75b58db5fc-5t9vr  3.14.10-photon-5-r1  ready
  chat-service-544d65cf5-kh8cb  3.14.10-photon-5-r1  ready
  music-store-1-5ff659779-mzts7  3.14.10-photon-5-r1  ready
  order-service-79c76df947-zxzsm  3.14.10-photon-5-r1  ready

Ready for the demo.
```

### Browser tabs

1. VCF Automation, `https://auto.gpu.set.lab`, org `goad`, Build &
   Deploy, the default project, namespace `music-store-<suffix>`.
2. Argo CD, Application `music-store-apps`. Open it from namespace
   `platform-<suffix>`, the GitOps tab, and log in with "VCF Automation".
3. GitHub: `gitops/runtimes/python.yaml`.
4. GitHub: `gitops/music-store-apps/workloads.yaml`.
5. GitHub: Pull requests.
6. The shop, `https://music.goad.gpu.set.lab`.

### Terminals

One to run the demo, and one left where you can see it, printing the
state every 15 seconds:

```bash
demos/runtime-patching/status.sh "$SHOP_CONTEXT" "$ARGO_CONTEXT" watch
```

## Run the demo

### 1. The shop on VKS (0:00)

Tab 1, VCF Automation, the namespace's VKS cluster `music-store`. Then
tab 2, Argo CD, `music-store-apps`, tree view.

**Show**

- Four Deployments: the store, cart, order and chat services.
- A pod's manifest: the container's image is the TrueSource Python image,
  pinned by digest. The service's code is a volume, `app`, whose `image`
  is the service's own, mounted read-only at `/app`.

**Why**: each app is only its code. The runtime under it is the
platform's, run as Broadcom ships it.

### 2. The runtime pointer (1:00)

Tab 3, `gitops/runtimes/python.yaml`. Then tab 4, `workloads.yaml`.

**Show**

- One line: `python-3.14`, one TrueSource image, by tag and digest.
- In `workloads.yaml`, every container's `image` is `python-3.14`, the
  line's name, never an image.

**Why**: the apps name a runtime line, the platform engineer owns what
the line means. Argo CD puts the pointer's image into every app.

### 3. Apps cannot bring their own (1:40)

The demo terminal:

```bash
demos/runtime-patching/guardrail.sh "$SHOP_CONTEXT"
```

**Show**: the cluster refuses a Deployment with a Python image from
Docker Hub:
`containers must run the platform runtime for python-3.14`.

**Why**: an admission policy, fed by the same pointer, keeps every app in
the shop's namespace on the platform's runtime. Nothing slips around the
patch.

### 4. Renovate finds a patch (2:20)

The demo terminal:

```bash
demos/runtime-patching/patch.sh "$SHOP_CONTEXT"
```

It turns Renovate on and runs it, and prints the pull request Renovate
opens. Tab 5, the pull request "Update runtime ... to v3.14.11-photon-5-r1".

**Show**: Files changed, one line, the tag and the digest. Its author is
`goad-renovate`, the platform's bot, not a person.

**Why**: Renovate watches Broadcom's registry for every runtime line, and
turns a new TrueSource build into a reviewable change.

### 5. The signature check (4:00)

The pull request, Checks, `verify-runtime`.

**Show**: its log, `python-3.14: signed by Broadcom, SLSA provenance
verified`. `patch.sh` prints the same line.

**Why**: only an image Broadcom signed, with a record of how it was built,
can become the runtime. One check at the one place a runtime enters the
platform.

### 6. Approve (5:00)

The pull request, Files changed, Review changes, Approve.

**Show**: `patch.sh` moves on by itself.

**Why**: a person still decides when the fleet's runtime changes, with
one click, after the machine has done the checking.

### 7. Renovate merges, Argo CD rolls (5:30)

`patch.sh` runs Renovate again, and it merges its pull request. Tab 2,
Argo CD, `music-store-apps`. Click Refresh.

**Show**

- The merge is `goad-renovate`'s.
- New ReplicaSets for all four services, one pod at a time.
- GitHub Actions: no `music-store-images` run. Nothing was built.

**Why**: the merge is the whole rollout. Every app on the line moves to
the patched runtime with no rebuild and no ticket to a developer.

### 8. Patched (9:00)

The demo terminal, when `patch.sh` ends. Then tab 6, the shop.

**Show**

- `The store's Python: 3.14.11`.
- The status terminal: every pod on the new tag, ready.
- The shop works as before.

**Why**: from a TrueSource release to every app patched, through one
reviewed line in git.

## After the demo

Nothing to put back: the shop runs the newest patch, as it does without
the demo. If the demo stopped early, turn Renovate back on:

```bash
demos/runtime-patching/reset.sh
```

It prints Renovate's open pull request, if there is one, to approve.
Then check `status.sh` shows `workflow active`.

## Troubleshooting

- **`setup.sh`: "had no other tag on main"**: the pointer has only had
  one tag. Wait for Renovate's next patch.
- **`setup.sh` fails at the merge**: your GitHub role cannot bypass the
  `main` ruleset. A maintainer or admin runs it.
- **`patch.sh`: Renovate opened no pull request**: `setup.sh` did not
  run, there is no newer build, or the Broadcom token has expired. The
  renovate run's log lists the updates it found. A `401` or
  `unauthorized` from the Broadcom registry there means the token has
  expired: renew it in all three places.
- **`verify-runtime` fails**: the image is not signed with
  `.github/cosign/truesource.pub`. Do not approve. If the log says
  `MANIFEST_UNKNOWN`, the digest is not Broadcom's. If the Broadcom
  login step fails, the token has expired.
- **Renovate does not merge after the approval**: its run's log says
  why. An approval from the pull request's author does not count.
- **Pods stay on the old tag**: click Refresh on `music-store-apps`. The
  ApplicationSet picks up a commit in about 5 minutes. A pod stuck in
  `ErrImagePull` means Harbor's proxy cache cannot reach Broadcom: its
  registry login, from the cloud admin's Terraform, has expired.
