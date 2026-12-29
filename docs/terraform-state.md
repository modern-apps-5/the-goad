# Terraform state

Where the state of the Terraform roots lives, how to set up a
machine to use it, and how it was set up in Gitea.

## Where it is

The lab's Gitea server has a Terraform state registry. Terraform's `http`
backend talks to it. Gitea stores the state, locks it during a run, and
keeps every version.

| Root | Gitea organization | State name |
|---|---|---|
| `terraform/cloud-admin/org` | `the-goad` | `goad-cloud-admin` |
| `terraform/cloud-admin/org-config` | `the-goad` | `goad-cloud-admin-org-config` |
| `terraform/cloud-admin/agentminder` | `the-goad` | `goad-cloud-admin-agentminder` |
| `terraform/cloud-admin/salt` | `the-goad` | `goad-cloud-admin-salt` |
| `terraform/cloud-admin/ops` | `the-goad` | `goad-cloud-admin-ops` |
| `terraform/platform-engineer` | `the-goad` | `goad-platform-engineer` |
| `terraform/agentic-ops` | `the-goad` | `goad-agentic-ops` |
| `terraform/security-admin` | `the-goad` | `goad-security-admin` |
| `terraform/vsphere-admin` | `the-goad` | `goad-runner` |

The state of `terraform/vsphere-admin` kept its old name, `goad-runner`,
from when the root was `terraform/runner`.

In Gitea, the states are under the organization's Packages.

## The files on your machine

| File | In git | Read at | Holds |
|---|---|---|---|
| `lab.auto.tfvars` | yes | `terraform plan` and `apply` | Every lab value that is not secret |
| `backend.tf` | yes | `terraform init` | Where the state is, how to lock it, and the shared user's name |
| `backend.hcl` | no | `terraform init` | The shared user's token, and nothing else |
| `terraform.tfvars` | no | `terraform plan` and `apply` | The passwords of the shared accounts, and the password hash |
| `.secrets/gitops-deploy-key` | no | `terraform apply` | Argo CD's deploy key (platform engineer only) |
| `.secrets/private-key.pem` | no | `terraform apply` | The GitHub App's private key (runner only) |

Those that are not in git each have an `.example` beside them that is,
or for the two keys, instructions in `terraform.tfvars.example`.

Lab values are in git so that they cannot differ between people. Only
what is secret has to be passed around.

`terraform/platform-engineer` and `terraform/agentic-ops` also need
`CF_ACCESS_TOKEN` in the environment, a Tanzu Platform token for
`goad-deployer`, for the Cloud Foundry provider. It expires in 30 minutes
and is not shared: get a new one for each run. The workflows get it with
the `cf-token` action.

`terraform/cloud-admin/agentminder` and `terraform/cloud-admin/salt` also read the state of `org-config`
with `terraform_remote_state`. A data source cannot read `backend.hcl`,
so on a machine also `export TF_HTTP_PASSWORD=<the same token>` before
`plan` and `apply`. The workflow sets it.

`terraform/agentic-ops` reads no other root's state, so it needs no
`TF_HTTP_PASSWORD` of its own. It logs in to AgentMinder with the admin
client that the cloud admin copied once into `terraform.tfvars`. Nothing
reads its state: the agents get their client secrets from Cloud Foundry
services that root makes. Anyone with the token can read the client secrets
in its state: see [decisions 41 and 50](decisions.md).

The token cannot go in `terraform.tfvars`. Terraform reads the backend
settings before it reads any variable, so a `backend` block cannot use
one. So `backend.tf` holds everything about the backend that is not
secret, and the token alone comes from `backend.hcl` at `init`.

## Everyone must use the same values

The state is shared, and Terraform makes the lab match the inputs of
whoever applies. If your inputs differ from a teammate's, your apply
changes what theirs set, and their next apply changes it back.

So these are team files, not personal ones. Get them from a teammate
and do not make your own.

| Value | Where | If yours differs |
|---|---|---|
| Deploy key | `terraform/platform-engineer/.secrets/gitops-deploy-key` | Terraform replaces the key in Argo CD's repository Secret with yours. Yours is not on the GitHub repository, so Argo CD can no longer read git and stops syncing. |
| `pais_admin_password_hash` | `terraform/platform-engineer/terraform.tfvars` | The hash is salted. A new hash of the same password is still a different value, so Terraform rewrites the Secret and Private AI Services restarts pods. Copy the hash itself. |
| `cloud_admin_password` | `terraform/cloud-admin/org/terraform.tfvars`, `terraform/cloud-admin/org-config/terraform.tfvars`, `terraform/cloud-admin/agentminder/terraform.tfvars`, and `terraform/cloud-admin/salt/terraform.tfvars` | Terraform changes the password of `cloud-admin`, the org's one local user. The later stages and everyone else's login then fail. It is the same value in all four files. |
| `music_store_db_password` | `terraform/platform-engineer/terraform.tfvars` | Terraform rewrites the KV in Secret Store. The next sync of `catalog-init` sets it on the database, and the shop's pods need a restart to pick it up. |
| `music_store_chat_api_key`, `incident_grafana_admin_password`, `incident_zammad_db_password`, `incident_zammad_admin_password` | `terraform/platform-engineer/terraform.tfvars` | Terraform rewrites the KV in Secret Store, and ESO copies the new value into the cluster. Keep the GitHub secret with the same name the same: `tanzu-apps` gives the incident apps the Grafana password from there. |
| `incident_qwen_api_key`, `incident_k8s_token` | `terraform/platform-engineer/terraform.tfvars` | Terraform rewrites the Cloud Foundry services. `tanzu-apps` pushes the same two from GitHub secrets, so the two copies differ until both match. |
| `incident_sidecar_token` | `terraform/agentic-ops/terraform.tfvars` | Terraform rewrites the `sc-*` Cloud Foundry services. `tanzu-apps` pushes the same value from the GitHub secret `INCIDENT_SIDECAR_TOKEN`, so the two copies differ until both match. |
| `agentminder_client_id`, `agentminder_client_secret` | `terraform/agentic-ops/terraform.tfvars` | Not written to the lab, but a wrong one fails the AgentMinder login. They are the default tenant's admin client, copied once from the Secret `ssp-ssp-secret-defaulttenantclient`. A new AgentMinder install makes a new client, so copy them again. |
| `ssp_registry_username` and `ssp_registry_password` | `terraform/cloud-admin/agentminder/terraform.tfvars` | Not written to the lab, but a wrong one fails the image pulls from Broadcom's registry. Terraform does write them into the Secret `ssp-registry`. |
| `avi_username` and `avi_password` | `terraform/cloud-admin/salt/terraform.tfvars` | Not written to the lab, but a wrong one fails the Avi login, and so the Salt server's DNS record. They are an Avi administrator's login. |
| `salt_root_password` | `terraform/cloud-admin/salt/terraform.tfvars` | The Salt UI's root password, the lab's admin password. Set only when the VM is made: a new value changes nothing on the running server until it is changed in the UI or the VM is replaced. |
| `harbor_admin_password` | `terraform/cloud-admin/org/terraform.tfvars` | Not written to the lab, but a wrong one fails the Harbor login. The Harbor Supervisor Service sets it. |
| `broadcom_registry_username` and `broadcom_registry_token` | `terraform/cloud-admin/org/terraform.tfvars` | Terraform writes them into the Harbor registry endpoint `tanzu-platform-content`. A wrong or expired token fails every pull of an image that Harbor has not cached yet. The token expires every 2 days: see [build.md](build.md#renew-the-broadcom-registry-token). |
| `music_store_robot_secret` | `terraform/cloud-admin/org/terraform.tfvars` and `terraform/platform-engineer/terraform.tfvars`, the same value | Terraform sets it on the Harbor robot account `robot$music-store+builder` only when `music_store_robot_secret_version` goes up. If it does, a value that differs from the GitHub secret `MUSIC_STORE_HARBOR_ROBOT_SECRET` fails the platform engineer's image pushes. |
| `ops_password` | `terraform/cloud-admin/org/terraform.tfvars` and `terraform/cloud-admin/ops/terraform.tfvars`, the same value | Not written to the lab, but a wrong one fails the VCF Operations login that makes the org's VCF SSO client. |
| `vcfa_api_token` | `terraform/platform-engineer/terraform.tfvars` | Not written to the lab, but a wrong one fails the login. It is an API token of `svc.platform_engineer@set.lab`, made by hand once. |
| `vcfa_password` | `terraform/cloud-admin/org/terraform.tfvars` | Not written to the lab, but a wrong one fails the login. It is the provider administrator's password. |
| `nsx_password` | `terraform/security-admin/terraform.tfvars` | Not written to the lab, but a wrong one fails the NSX login. |
| `vcenter_password` | `terraform/vsphere-admin/terraform.tfvars` | Not written to the lab, but a wrong one fails the login. |
| GitHub App's private key | `terraform/vsphere-admin/.secrets/private-key.pem` | Terraform replaces the key in the Secret `github-app` with yours. If yours is not a key of that App, the runner's pods cannot register after their next restart. |

The repository secrets in GitHub are one more copy of these values
and of the state token. The workflows apply with them. When one
of these values changes, change the repository secret too:
[terraform/vsphere-admin/README.md](../terraform/vsphere-admin/README.md) lists which
secret holds which value.

Quota, VM classes, zone, and policy names are not on this list any more.
They are in `lab.auto.tfvars`, in git, so everyone has the same ones. To
change one, change that file and commit it; the change is then reviewed
like any other.

The simplest rule: keep one copy of each of these in the team's password
manager, and copy the whole file.

- `terraform/cloud-admin/org/terraform.tfvars` (three passwords)
- `terraform/cloud-admin/org-config/terraform.tfvars` (one password)
- `terraform/cloud-admin/agentminder/terraform.tfvars` (the same password,
  and the registry login)
- `terraform/cloud-admin/salt/terraform.tfvars` (the same password, and the
  Avi login)
- `terraform/platform-engineer/terraform.tfvars` (one API token, one
  hash, and the music store's, platform tools' and incident apps'
  passwords and keys)
- `terraform/agentic-ops/terraform.tfvars` (AgentMinder's admin client and
  the sidecar token)
- `terraform/cloud-admin/ops/terraform.tfvars` (the VCF Operations
  password, the same as in `org`)
- `terraform/security-admin/terraform.tfvars` (the NSX password)
- `terraform/platform-engineer/.secrets/gitops-deploy-key`
- The token for `backend.hcl`

Before you apply, run `terraform plan`. With the shared files it shows
no changes, or only the change you mean to make. If it shows a change to
`gitops_repository`, `pais_static_credentials`, or `vcfa_org_local_user`
that you did not intend, your files differ. Stop and compare them.

### The deploy key

It is one key pair. The public half is on the GitHub repository, under
Settings, Deploy keys, as `goad-argocd-read`, read-only. The private half
is the file above. Terraform puts it in the Secret `gitops-repo` in the
`platform` namespace, and Argo CD uses it to read this repository.

Make a new key pair only when you mean to replace it for everyone: add
the new public half to the repository, give the new private half to the
team, apply, then delete the old deploy key on GitHub.

## Set up a machine

In each root:

```sh
cp backend.hcl.example backend.hcl
chmod 600 backend.hcl
```

Put the token of the Gitea user `goad-terraform` in `backend.hcl`. It is
the only line. Get the token from a teammate, through a password manager
or a direct message. Never through git or email.

Then get the shared `terraform.tfvars` files and the deploy key the same
way: see "Everyone must use the same values" above.

```sh
terraform init -backend-config=backend.hcl
terraform plan
```

The plan shows no changes if nobody is in the middle of one.

After `init`, Terraform also keeps the backend settings, token included,
in `.terraform/terraform.tfstate` in that root. Git ignores `.terraform/`
too.

## What the state holds

Passwords, a token, and a private key: the VCF Automation provider
administrator password, the `cloud-admin` password, the VCF Operations
password, the platform engineer's API token, the Argo CD deploy key, the
Private AI Services password hash, the values written to Secret Store and
to the Cloud Foundry services, and the AgentMinder clients' secrets. Anyone
with the shared token can read them. Treat the token as you would those.

## How it was set up in Gitea

Once, by a Gitea administrator. Nothing has to be enabled on the server:
the package registry is on by default, and the state is created at the
first `terraform init` that migrates or writes one.

1. Create the organization `the-goad`.
2. Create the user `goad-terraform`.
3. In the organization, create a team with the **Packages** unit set to
   **Write**, and add `goad-terraform` to it. Being a member of the
   organization is not enough.
4. As `goad-terraform`, create an access token with the permission
   **package: Read and Write** and nothing else.

## When it goes wrong

| What Terraform says | Cause | Fix |
|---|---|---|
| `Backend initialization required` | No `terraform init` on this machine since the backend was added | `terraform init -backend-config=backend.hcl` |
| `HTTP remote state endpoint requires auth`, at the lock | Gitea answered `401 reqPackageAccess`. Wrong token, or the user's team does not have Packages set to Write. Reading can still work in the second case. | Check the token. Then check the team. |
| `Error acquiring the state lock`, with a lock ID | Someone is applying, or a run was killed and left its lock | Wait. If the run is dead: `terraform force-unlock <ID>` |
| A certificate error | `skip_cert_verification` is not set | It is set in `backend.tf`. Pull, and run `init` again. |

To check the token without Terraform:

```sh
curl -sk -o /dev/null -w '%{http_code}\n' -u goad-terraform:TOKEN \
  https://git.gpu.set.lab/api/packages/the-goad/terraform/state/goad-cloud-admin
```

`200` is good. `401` is a wrong token. A `404` means the token is
accepted and that state does not exist.

## Going back to an earlier state

Gitea keeps each version under its serial number.

```sh
# The current state. Its "serial" is the newest version.
curl -sk -u goad-terraform:TOKEN https://git.gpu.set.lab/api/packages/the-goad/terraform/state/NAME

# An earlier one
curl -sk -u goad-terraform:TOKEN https://git.gpu.set.lab/api/packages/the-goad/terraform/state/NAME/versions/SERIAL \
  -o earlier.tfstate
```

To put an earlier one back, raise the `serial` in the file above the
current one and run `terraform state push earlier.tfstate`. Do this only
when you know why the current state is wrong.

## Replacing the token

Create a new token for `goad-terraform` in Gitea and delete the old one.
Everyone puts the new one in every `backend.hcl` file and runs
`terraform init -reconfigure -backend-config=backend.hcl`.

## Pointing at another Gitea, organization, or state name

Change `backend.tf` and commit it. Everyone then runs
`terraform init -reconfigure -backend-config=backend.hcl`. Changing the
address does not move the state: copy it first with
`terraform init -migrate-state`.

The reasons for this backend are in [decisions.md](decisions.md), number
22.
