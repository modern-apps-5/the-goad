# VM Service with GitOps: the users VM, run from git

> **Draft.** Every step was rehearsed on `music-users` with Argo CD on
> 2026-12-08, and the scripts were run against the lab (see
> [Rehearsal results](#rehearsal-results)). The browser tabs and what
> they show were not walked through yet.

A fifteen-minute demo of modern VM management. The music store's users
service runs on a VM, `music-users`, made by VM Service from
`gitops/music-store/users-vm.yaml`. Resize it with a pull request, watch
Argo CD put it back when someone changes or deletes it by hand, and roll
its disk back to a snapshot.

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
| 2:30 | 3. Argo CD applies it, VM Service holds it | Argo CD, `music-store`; terminal |
| 5:30 | 4. The maintenance window | Terminal; the store's Admin login |
| 7:00 | 5. Someone changes it by hand | Terminal; Argo CD |
| 10:00 | 6. A snapshot, and back to it | Terminal; the store's Admin login |
| 13:00 | 7. Back to git | GitHub, the history of `users-vm.yaml` |

Argo CD's sync of the pull request runs the Application's hooks for about
two and a half minutes. Step 3 fills that time.

## Before the demo

### What you need

- A browser on the lab network that resolves `*.goad.gpu.set.lab`.
- Write access to the GitHub repository `modern-apps-5/the-goad`, to
  merge to `main`.
- A VCF Automation user in org `goad`, in the group
  `ans-platform-engineer@set.lab`.
- For the scripts: `gh`, logged in with that GitHub access, the `vcf`
  CLI, `kubectl`, `jq`, `perl` and `curl`.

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
and Healthy with no sync running, that `music-users` is PoweredOn with
that class applied and nothing waiting, that it has no snapshot, and
that the users service answers on `/health` from your machine. It ends
with `Ready for the demo.`:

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
seconds, says when a class waits for a power cycle, and says when Argo
CD has a sync running:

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
- `users-vm.yaml`: the same VM as YAML. The cloud-init that installs the
  Salt minion, the `VirtualMachine`, and the `VirtualMachineService` that
  gives it a load balancer.
- `salt/states/music-users`: how Salt runs the users service.
  `release.yaml` names the release it runs, built from
  `apps/music-store/users`.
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

### 3. Argo CD applies it, VM Service holds it (2:30)

Tab 3. Click **Refresh** on `music-store`: in this lab Argo CD polls git
less often than every six minutes. Then the terminal.

**Show**

- Application `music-store`: the new commit, Synced, within seconds of
  the refresh. `music-users`'s live manifest: `className:
  best-effort-medium`.
- The terminal: `class best-effort-medium wanted, best-effort-small
  applied (waits for a power cycle: ClassNameChanged)`.
- Tab 1: the VM's **VM Class** section already says `best-effort-medium`,
  2 vCPUs, 8 GiB. That is the class asked for, not what runs: the VM
  still has 4 GiB until step 4. `free -h` in the web console, or the
  VM's memory in vCenter, shows what runs.
- Tab 4: the admin login still works. Nothing restarted.
- The terminal: `sync running since ...` while Argo CD runs the
  Application's hooks, `catalog-endpoints`, `catalog-init` and
  `shop-endpoints`. Wait until it is gone, about two and a half minutes.

**Why**: VM Service does not resize a running VM under the users service.
The new size waits for the VM's next power cycle, the team's maintenance
window. A restart from inside the guest is not enough; a power off and
on is.

### 4. The maintenance window (5:30)

Only once the terminal shows no sync running, power the VM off, in tab 1
or with:

```bash
kubectl --context "$STORE_CONTEXT" patch virtualmachine music-users \
  --type merge -p '{"spec":{"powerState":"PoweredOff"}}'
```

Do not power it on. `users-vm.yaml` says `powerState: PoweredOn`, and
Argo CD's self-heal puts that back by itself. In rehearsal: Argo CD set
`PoweredOn` 8 s after the power off, the VM ran at `best-effort-medium`
13 s after it, and the users service answered 25 s after it.

**Show**

- The terminal: `class best-effort-medium wanted, best-effort-medium
  applied`.
- Tab 1: 2 CPU, 8 GiB.
- Tab 4: the admin login is back. The storefront stayed up the whole
  time: only admin login depends on this VM.

**Why**: the size changed with no ticket and no console session. The
only thing done by hand, the power off, did not last.

**Order matters.** While a sync runs its hooks, Argo CD holds back
self-heal and every newer commit. Power off during the sync of step 3,
and the VM stays off until the hooks finish.

### 5. Someone changes it by hand (7:00)

Change the VM outside git, then delete it:

```bash
kubectl --context "$STORE_CONTEXT" patch virtualmachine music-users \
  --type merge -p '{"spec":{"className":"best-effort-large"}}'
kubectl --context "$STORE_CONTEXT" delete virtualmachine music-users --wait=false
```

**Show**

- The class: Argo CD puts `best-effort-medium` back. In rehearsal, 7 s,
  with no restart.
- The deleted VM: Argo CD marks `music-store` OutOfSync and makes a new
  `music-users` from git. In rehearsal: a new VM PoweredOn 18 s after
  the delete, and the users service answering, applied again by
  Salt from the release in `salt/states/music-users/release.yaml`. Not rehearsed with Salt yet. Tab 1 shows the new VM.
- Tab 4: the admin is logged out. The login tokens were on the old VM's
  disk.

**Why**: git is the source of truth. A change by hand does not last, and
a VM that is lost is a VM that is made again, the same as before.

**Gap**: Argo CD has no health check for `VirtualMachine`: its health is
empty in the Application. A custom health check in Argo CD would show a
VM that is off or failing.

### 6. A snapshot, and back to it (10:00)

Take a snapshot. It is one small manifest:

```bash
kubectl --context "$STORE_CONTEXT" apply -f - <<'EOF'
apiVersion: vmoperator.vmware.com/v1alpha5
kind: VirtualMachineSnapshot
metadata:
  name: users-before-change
spec:
  vmName: music-users
  memory: false
EOF
```

**Show**

- The terminal: `Snapshots: 1: users-before-change`. In rehearsal it was
  ready in a second, with no restart.
- Tab 4: log in as admin. The login token is written to the VM's disk,
  after the snapshot.

Then go back to the snapshot:

```bash
kubectl --context "$STORE_CONTEXT" patch virtualmachine music-users \
  --type merge -p '{"spec":{"currentSnapshotName":"users-before-change"}}'
```

**Show**

- Tab 4: the admin is logged out. The disk went back to before the
  login.
- The terminal: the VM PoweredOn again. A snapshot without memory
  reverts to powered off, and Argo CD's self-heal put `PoweredOn` back
  4 s after the revert. The users service was down about 20 s.

**Why**: a snapshot is a manifest too, and the way back for the guest's
disk. Git stays the way back for the VM's shape: a revert puts back the
spec stored in the snapshot, and Argo CD then puts back what git says.
Take the snapshot after the resize, as here, so the two agree.

### 7. Back to git (13:00)

Tab 2, History.

**Show**: one commit for the resize, with a person and a review behind
it. Nothing else changed in git: the power off, the change by hand and
the delete all went back to it.

**Why**: every lasting change to the VM is in git's history.

## Rehearsal results

### On a throwaway VM, 2026-12-07

A VM like `music-users` (`ubuntu-24.04-cloud`, `best-effort-small`,
cloud-init, a `VirtualMachineService`), made by hand in
`music-store-<suffix>`, outside Argo CD. VM Service API `v1alpha5`. Times
are from one run each.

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

### On `music-users` with Argo CD, 2026-12-08

| Step | Change | What happened |
|---|---|---|
| 2–3 | Pull request #144, `className` medium | After a Refresh, Argo CD applied it in 7 s: class pending. The whole sync, with hooks, took 2.5 min |
| 4 | `powerState: PoweredOff` by hand, after the sync | Self-heal set `PoweredOn` in 8 s, VM on at medium in 13 s (2 CPU, 8192M), users service in 25 s. The self-heal sync ended in under a second, without the hooks |
| 5 | `className` large by hand | Self-heal put medium back in 7 s. No restart, users service up throughout |
| 5 | `kubectl delete` the VM | OutOfSync in 12 s, a new VM PoweredOn in 18 s, users service in 52 s. Admin logged out |
| 6 | Snapshot, admin login, revert | Snapshot ready in 1 s. After the revert the login token was gone. Self-heal set `PoweredOn` in 4 s; users service down about 20 s |
| — | `reset.sh` with work to do | Pull request #145, then 377 s waiting for Argo CD, which had not polled git (fixed: `reset.sh` now asks for a refresh). Power cycle back to small in 12 s, snapshot deleted, users service up |

An earlier run that night stopped on two faults in the lab, not in the
demo: vSphere refused a power on (`The host is reporting errors in its
attempts to provide vSphere HA support`), and Secret Store was down
because a vSphere Pod VM of its own was left half deleted on one host.
While Secret Store was down, `catalog-init` could not finish, and Argo CD
synced nothing in `music-store` for 40 minutes. Pull requests #142 and
#143 were merged and undone in that run.

### What this means for `users-vm.yaml`

- A resize in git is safe to merge any time. It takes effect at the next
  power off and on, not before.
- A new version of the users service is a commit to
  `apps/music-store/users`. `music-users-release.yml` publishes a release
  and opens a deploy pull request. Salt applies it within 5 minutes of the
  merge, with no `instanceID` change and no restart.
- A snapshot revert changes the VM's spec, which Argo CD then puts back
  to what git says.
- The sync of a new commit runs all of `music-store`'s hooks, and they
  need Secret Store. A self-heal right after that sync did not run them
  again and took seconds. The first self-heal of a commit that had not
  been synced by itself did run them, and took minutes. A separate Argo
  CD Application for `users-vm.yaml`, with no hooks, would heal the VM in
  seconds always, and keep the catalog's hooks out of the VM's way. That
  is a change to `terraform/platform-engineer/gitops.tf`, not made here.

## After the demo

```bash
demos/vm-service-gitops/reset.sh "$STORE_CONTEXT" "$ARGO_CONTEXT"
```

If `users-vm.yaml` on `main` is not at `best-effort-small`, it opens and
merges one pull request that puts it back, asks Argo CD to refresh, and
waits for it to apply the change. If the VM runs with another class, it
powers `music-users` off and on: under a minute without admin login; the
storefront stays up. It retries a power on that vSphere refuses. Then it
deletes `music-users`'s snapshots, waits for `/health`, and waits for
Argo CD's sync to finish its hooks. About five minutes. It can run again
after a failure: it skips what is already back. Then check:

```bash
demos/vm-service-gitops/check.sh "$STORE_CONTEXT" "$ARGO_CONTEXT"
```

## Troubleshooting

- **Argo CD does not pick up the merge**: it polls git less often than
  every six minutes in this lab. Click Refresh on `music-store`.
- **The class stays at the old size after the merge**: expected. It
  applies at the next power off and on, not at a restart.
- **The VM stays off after the power off in step 4**: a sync was still
  running. `status.sh` says so. Argo CD puts `PoweredOn` back when the
  sync ends.
- **A change to the users service does nothing**: it is a commit to
  `apps/music-store/users`, not to `users-vm.yaml`. It reaches the VM
  within 5 minutes of merging the deploy pull request that
  `music-users-release.yml` opens. No `instanceID` change, no restart.
- **`check.sh` says a sync is running**, or a sync does not end:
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
