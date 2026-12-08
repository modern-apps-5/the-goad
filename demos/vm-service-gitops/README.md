# VM Service with GitOps: the users VM, run from git

> **Draft.** The steps below come from a rehearsal on a throwaway VM in
> `music-store-<suffix>`, made by hand, outside Argo CD. What VM Service
> does is measured (see [Rehearsal results](#rehearsal-results)). Steps
> marked *(to verify)* depend on how Argo CD's self-heal meets VM
> Service, which the rehearsal could not show.

A fifteen-minute demo of modern VM management. The music store's users
service runs on a VM, `music-users`, made by VM Service from
`gitops/music-store/users-vm.yaml`. Resize it with a pull request, watch
Argo CD put it back when someone changes it by hand, and take a snapshot
before a change.

The point: a VM is not a ticket and a console session any more. It is a
YAML file next to the cluster and the database, reviewed like code,
applied by Argo CD, and held to what git says. The VMs a team keeps get
the same workflow as its containers and its DSM database.

This demo changes `main`: it merges one pull request. `reset.sh` merges a
second to put the lab back.

## What the audience sees

| Layer | Runs as | In git |
|---|---|---|
| Storefront, cart, orders | Containers in the VKS cluster `music-store` | `gitops/music-store-apps/` |
| Users service (admin login) | **VM `music-users`, VM Service** | `gitops/music-store/users-vm.yaml` |
| Catalog | Postgres from Data Services Manager | `gitops/music-store/catalog.yaml` |

## Steps

| Time | Step | Screen |
|---|---|---|
| 0:00 | 1. The starting point | VCF Automation, `music-store-<suffix>`; GitHub, `users-vm.yaml` |
| 1:30 | 2. Resize by pull request | GitHub, `users-vm.yaml`, edit and merge |
| 3:00 | 3. Argo CD applies it, VM Service holds it | Argo CD, `music-store`; terminal |
| 4:00 | 4. The maintenance window | Terminal; the store's Admin login |
| 7:00 | 5. Someone changes it by hand *(to verify)* | VCF Automation; Argo CD |
| 10:00 | 6. A snapshot before a change *(to verify)* | Terminal; VCF Automation |
| 14:00 | 7. Back to git | GitHub, the history of `users-vm.yaml` |

## Before the demo

### What you need

- A browser on the lab network that resolves `*.goad.gpu.set.lab`.
- Write access to the GitHub repository `modern-apps-5/the-goad`, to
  merge to `main`.
- A VCF Automation user in org `goad`, in the group
  `ans-platform-engineer@set.lab`.
- For the scripts: `gh`, logged in with that GitHub access, the `vcf`
  CLI, `kubectl`, `jq` and `perl`.

### Make your vcf contexts

As in [platform-engineer-automation](../platform-engineer-automation):
one context for the Supervisor Namespace `music-store-<suffix>`, where
the VM runs, and one for `platform-<suffix>`, where Argo CD runs.

```bash
vcf context list | grep -e ':music-store-' -e ':platform-'
STORE_CONTEXT=goad:music-store-8q8l6:default-project
ARGO_CONTEXT=goad:platform-9pq9n:default-project
```

The session lasts about half an hour. Refresh it just before the demo:
`vcf context refresh goad`.

### Check the lab

```bash
demos/vm-service-gitops/check.sh "$STORE_CONTEXT" "$ARGO_CONTEXT"
```

It changes nothing. It checks that `users-vm.yaml` on `main` says
`className: best-effort-small`, that Application `music-store` is Synced
and Healthy, that `music-users` is PoweredOn with that class applied and
nothing waiting, that it has no snapshot, and that the users service
answers on `/health` from your machine. It ends with `Ready for the
demo.`:

```
On main:      music-users className best-effort-small; cloud-init instanceID music-users-1
Argo CD:      music-store Synced, Healthy, at 6d76880
VM:           music-users PoweredOn, class best-effort-small wanted, best-effort-small applied
Snapshots:    0
Users:        /health ok

Ready for the demo.
```

### Terminal

Leave this running where you can see it. It prints the state every 10
seconds, and says when a class waits for a power cycle:

```bash
demos/vm-service-gitops/status.sh "$STORE_CONTEXT" "$ARGO_CONTEXT" watch
```

### Browser tabs

1. VCF Automation, `https://auto.gpu.set.lab`, org `goad`, Build &
   Deploy, the default project, namespace `music-store-<suffix>`, Virtual
   Machines, `music-users`.
2. GitHub: `gitops/music-store/users-vm.yaml`.
3. Argo CD, Application `music-store`. Open it from namespace
   `platform-<suffix>`, the GitOps tab, and log in with "VCF Automation".
4. The music store, its Admin login.

## Run the demo

### 1. The starting point (0:00)

Tab 1, then tab 2.

**Show**

- `music-users`: PoweredOn, class `best-effort-small` (2 CPU, 4 GiB),
  image `ubuntu-24.04-cloud`.
- `users-vm.yaml`: the same VM as YAML. The cloud-init that installs
  the users service, the `VirtualMachine`, and the `VirtualMachineService`
  that gives it a load balancer.
- Tab 4: log in as admin. That login is this VM.

**Why**: nobody built this VM by hand. VM Service made it from git, the
way VKS made the cluster next to it.

### 2. Resize by pull request (1:30)

Tab 2. Edit in the browser.

**Show**

- Change `className: best-effort-small` to `className: best-effort-medium`
  (2 CPU, 8 GiB).
- Commit to a new branch, open the pull request, merge it.

**Why**: the size of a VM is a reviewed change with a person behind it,
not a request in a queue.

### 3. Argo CD applies it, VM Service holds it (3:00)

Tab 3, then the terminal.

**Show**

- Application `music-store`: the new commit, Synced. `music-users`'s live
  manifest: `className: best-effort-medium`.
- The VM's condition `VirtualMachineClassConfigurationSynced` is `False`,
  reason `ClassNameChanged`. Its status still says `best-effort-small`.
- Tab 4: the admin login still works. Nothing restarted.

**Why**: VM Service does not resize a running VM under the users service.
The new size waits for the VM's next power cycle, the team's maintenance
window. A restart from inside the guest is not enough; a power off and
on is.

### 4. The maintenance window (4:00)

Only after step 3 shows the new commit Synced, power the VM off, in tab 1
or with:

```bash
kubectl --context "$STORE_CONTEXT" patch virtualmachine music-users \
  --type merge -p '{"spec":{"powerState":"PoweredOff"}}'
```

Do not power it on. `users-vm.yaml` says `powerState: PoweredOn`, and
Argo CD's self-heal puts that back by itself: in rehearsal, about ten
seconds after the power off. So the change by hand is undone by git, and
that undo is the power cycle the resize needs. Off takes seconds. On,
with the new hardware, took about two minutes in rehearsal on a
throwaway VM; the users service answered ten seconds after.

**Order matters.** A self-heal is a sync of the whole Application
`music-store`, and it runs the Application's Sync hooks again:
`catalog-endpoints`, `catalog-init` and `shop-endpoints`. That took over
three minutes in rehearsal, and while it runs, Argo CD holds back every
newer commit. Power off before the resize is synced, and the resize waits
for the hooks. `status.sh` shows a running sync.

**Show**

- The VM's status class: `best-effort-medium`, condition synced.
- The guest: 8 GiB.
- Tab 4: the admin login is back. The storefront stayed up the whole
  time: only admin login depends on this VM.

**Why**: the size changed with no ticket and no console session. The
only thing done by hand, the power off, did not last.

### 5. Someone changes it by hand (7:00) *(to verify)*

Change `music-users` outside git, in tab 1 or with `kubectl`, or delete
it.

**Show**: Argo CD marks `music-store` OutOfSync and, with self-heal on,
puts the VM back as git says.

**Why**: git is the source of truth. A change by hand does not last, so
it cannot drift silently.

Confirmed for a power off (step 4): Argo CD put `powerState` back in
about ten seconds. Not yet rehearsed: a change to `className` by hand,
and deleting the VM.

**Gap**: Argo CD has no health check for `VirtualMachine`: its health is
empty in the Application. With the VM off, the Application showed
Progressing only because of the self-heal's hooks, not because of the VM.
A custom health check in Argo CD would show the VM itself.

### 6. A snapshot before a change (10:00) *(to verify)*

A `VirtualMachineSnapshot` is one small manifest. In rehearsal it was
ready within a second, with no restart of the guest.

To revert, set the VM's `spec.currentSnapshotName` to the snapshot.
In rehearsal the revert took about five seconds. VM Service rolled back
the disk **and replaced the VM's spec with the one stored in the
snapshot**: a `className` changed after the snapshot went back to the
old one. A snapshot without memory (`memory: false`) also left the VM
powered off, with `spec.powerState: PoweredOff`. Powering on took about
70 seconds, and the service answered about 15 seconds after.

**For this demo**: on `music-users`, Argo CD self-heal would at once set
`className` and `powerState` back to what git says. So show the revert
as the way back for the guest's disk, and git as the way back for the
VM's shape. Rehearse it with the Application's self-heal on before
relying on it, or turn self-heal off for the step.

### 7. Back to git (14:00)

Tab 2, History.

**Show**: one commit for the resize, with a person and a review behind
it.

**Why**: every change to the VM is in git's history.

## Rehearsal results

Measured on 2026-12-07 on a throwaway VM like `music-users`
(`ubuntu-24.04-cloud`, `best-effort-small`, cloud-init, a
`VirtualMachineService`), in `music-store-<suffix>`, VM Service API
`v1alpha5`. Times are from one run each.

| Change | What VM Service did | Guest |
|---|---|---|
| Create the VM | PoweredOn in 43 s | Service answering in about 60 s |
| `className` small → medium, VM running | Accepted. Condition `VirtualMachineClassConfigurationSynced` False, reason `ClassNameChanged`. Nothing else for 4 minutes | No restart, still 4 GiB |
| `nextRestartTime: now` (guest restart) | Restarted the guest, class still pending | Down about 6 s, still 4 GiB |
| `powerState` Off, then On | Class applied while off. Power on took 2 min 13 s | Answering 12 s after, 8 GiB |
| `VirtualMachineSnapshot`, `memory: false` | Ready within a second | No restart |
| `currentSnapshotName` (revert) | Disk and spec rolled back in about 5 s; VM left PoweredOff, spec `PoweredOff` | Change on disk gone |
| Change the cloud-init Secret, then restart | Nothing | Still the old config |
| Change `bootstrap.cloudInit.instanceID`, then restart | Accepted. The restart came about 2.5 minutes after the request | cloud-init ran again with the new Secret, down about 5 s |

Measured on 2026-12-08 on `music-users` itself, with Argo CD:

| Change | What happened |
|---|---|
| `powerState: PoweredOff` by hand | Argo CD's self-heal put `PoweredOn` back in about 10 s. The guest was already shutting down, so the VM went off |
| Power on after that | **Failed**: `hard set power state to poweredOn failed The host is reporting errors in its attempts to provide vSphere HA support`. VM Service did not try again for over 5 minutes. A changed annotation made it reconcile, and the VM was on 80 s later. Admin login was down 7 minutes |
| The self-heal sync | Ran the Application's Sync hooks again. `catalog-endpoints` took 3 min 42 s. `catalog-init` waited for good: Secret Store refused connections (`dial tcp ...:8200: connect: connection refused`), from the cluster and from a laptop |
| A pull request merged during that sync (`className` medium, #142) | Argo CD saw it in 6 s after a refresh, OutOfSync, but did not apply it: the self-heal sync was still running. Undone by #143 |

The rehearsal stopped there, with Secret Store down. Not yet rehearsed
with Argo CD: the resize applied by a power cycle, a change to the class
by hand, deleting the VM, a snapshot revert, and `reset.sh` with work to
do.

What this means for `users-vm.yaml`:

- A resize in git is safe to merge any time. It takes effect at the next
  power off and on, not before.
- A new version of the users service in the Secret takes effect only
  with a new `instanceID` in the same commit, and a restart.
- A snapshot revert changes the VM's spec, which Argo CD then sees as a
  difference from git.
- Any change by hand to the VM starts a self-heal of all of
  `music-store`, hooks and all. A separate Argo CD Application for
  `users-vm.yaml`, with no hooks, would heal the VM in seconds and leave
  the catalog's hooks alone. That is a change to
  `terraform/platform-engineer/gitops.tf`, not made here.

## After the demo

```bash
demos/vm-service-gitops/reset.sh "$STORE_CONTEXT"
```

If `users-vm.yaml` on `main` is not at `best-effort-small`, it opens and
merges one pull request that puts it back, and waits for Argo CD to apply
it. If the VM runs with another class, it powers `music-users` off and
on, which takes the admin login away for about two and a half minutes;
the storefront stays up. Then it deletes `music-users`'s snapshots and
waits for `/health`. It can run again after a failure: it skips what is
already back. Then check:

```bash
demos/vm-service-gitops/check.sh "$STORE_CONTEXT" "$ARGO_CONTEXT"
```

## Troubleshooting

- **The class stays at the old size after the merge**: expected. It
  applies at the next power off and on, not at a restart.
- **The VM takes about two minutes to power on after a resize**: expected
  in rehearsal. The users service answers about ten seconds after.
- **A change to the cloud-init in `users-vm.yaml` does nothing**:
  cloud-init runs once per `instanceID`. Change `instanceID` in the same
  commit, then restart the VM.
- **The VM is powered off after a snapshot revert**: a snapshot without
  memory reverts to powered off. Power it on, or let Argo CD put
  `powerState` back.
- **`check.sh` says a sync is running**, or the resize does not sync:
  `status.sh` prints what the sync waits for. If it is a hook, such as
  `catalog-init`, look at its pod in `music-store-<suffix>`. Its
  `vault-agent-init` container needs Secret Store: `connection refused`
  in its log means Secret Store is down, and nothing in `music-store`
  syncs until it is back.
- **The VM stays PoweredOff after a power cycle**, with a Warning event
  `hard set power state to poweredOn failed The host is reporting errors
  in its attempts to provide vSphere HA support`: vSphere refused the
  power on, and VM Service waits many minutes before it tries again.
  Change any annotation on the VM to make it try now:

  ```bash
  kubectl --context "$STORE_CONTEXT" annotate virtualmachine music-users \
    demos.goad/power-retry="$(date +%s)" --overwrite
  ```

  `reset.sh` does this itself. Have the vSphere admin look at HA on the
  cluster before the demo.
- **`You must be logged in to the server`**: the vcf session expired.
  `vcf context refresh goad`, then run the script again.
