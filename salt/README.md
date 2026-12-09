# Salt states

Salt states for VMs that the cloud admin's VMware Salt master manages.
The master serves `salt/states` from `main` with gitfs. See
[decision 58](../docs/decisions.md).

The platform engineer owns these states.

| Path | What it is |
|---|---|
| `states/top.sls` | Which minion gets which state. |
| `states/music-users/` | The users service of the music store: `init.sls`, its systemd unit, and `release.yaml`, the release it runs. |

## How a minion gets a state

`top.sls` matches the grain `role`. The minion's cloud-init sets the grain.
`role: music-users` gets the state `music-users`. A new state needs a
`top.sls` entry and a role.

## How a change reaches a VM

The states hold no application code. The users service's code is in
`apps/music-store/users`. A push to `main` there makes
`music-users-release.yml` publish a GitHub Release and open a deploy pull
request that sets `states/music-users/release.yaml`. Do not edit that
file by hand.

Merge to `main`. The master reads git. Each minion runs `state.apply` at
start and every 5 minutes, so the change arrives within 5 minutes. No VM
restart, and no change to `users-vm.yaml`.

Do not make files under `music-users/` in the Salt UI. `sseapi` comes first
and would shadow git.
