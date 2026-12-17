# Cloud admin, stage 2: inside the org

The cloud admin's second Terraform root. It logs in to the org that
[../org](../org) created, as the org's one local user `cloud-admin`, and
configures things inside it. Apply `terraform/cloud-admin/org` first. The
state is `goad-cloud-admin-org-config`.

| File | What it creates |
|---|---|
| `users.tf` | The VCF SSO users and groups in the org, and what they may do. |
| `avi.tf` | The org's Avi Service Engine Group. |
| `agentminder.tf` | The project `cloud-admin`, the AgentMinder Supervisor Namespace, and the VKS cluster `agentminder`. |
| `infra-vpc.tf` | The infra VPC `infra-ans-cluster` and its VPCAttachment. |
| `infra-namespace.tf` | The infra Supervisor Namespace, for the infra services such as Salt. |
| `infra-images.tf` | The content library `infra-images`. |
| `outputs.tf` | The names that `terraform/cloud-admin/agentminder` and `terraform/cloud-admin/salt` read. |

## Users

VCF SSO users and groups are AD accounts and groups that sign in through
the VCF Identity Broker. They do not exist in the org until they are
imported. `users.tf` imports them with `POST /cloudapi/1.0.0/groups` or
`/users` and `providerType` `OAUTH`.

- Platform engineers are the members of the group
  `platform_engineer_group` (`ans-platform-engineer@set.lab`), not users
  named one by one. The group is imported with the org role Organization
  User. It must be provisioned in the Identity Broker first. A member
  becomes a user of the org at the first login.
- ProjectRoleBindings (`authorization.cci.vmware.com/v1alpha1`, named
  `cci:group:set.lab:ans-platform-engineer`, applied server side) make the
  group admin of `platform_engineer_project` (`default-project`). VCF
  Automation requires the name `cci:group:<domain>:<group>`.
- The AD service account `platform_engineer_automation_user`
  (`svc.platform_engineer@set.lab`) is imported as Organization
  Administrator. It is the platform engineer's automation login:
  `terraform/platform-engineer` uses an API token of this user.

A new AD user can log in only after the Identity Broker syncs the
directory (VCF Operations, Fleet Management, Identity & Access, VCF SSO).

## Avi

`avi.tf` creates the Service Engine Group `goad-se-group`: two 1-vCPU,
2 GB Service Engines shared by all virtual services. Every load balancer
in the org runs on them.

The platform engineer used to create it. It is here now because the
AgentMinder namespace below names it, and this root runs first.
`terraform/platform-engineer` only names it.

The group moved here from the platform engineer's state with a one-shot
`import` block and `removed` blocks, applied once in the lab and then
deleted from the code. [Decision 6](../../../docs/decisions.md) has the reason.

## AgentMinder

`agentminder.tf` makes what AgentMinder runs on. AgentMinder itself is
[../agentminder](../agentminder).

- The project `cloud_admin_project` (`cloud-admin`), applied with
  `kubectl_manifest` on the org API. It uses `server_side_apply`: the API
  refuses the last-applied annotation of a client-side apply, with "Only
  project spec can be updated". Platform engineers have no role in it.
- A Supervisor Namespace `agentminder-xxxxx` in that project. It names the
  Service Engine Group.
- The VKS cluster `agentminder` (`vcfa_vks_cluster`): one control plane
  (`best-effort-medium`) and three workers (`best-effort-large`), cluster
  class `builtin-generic-v3.7.0`, Kubernetes `v1.36.2+vmware.2`.
  AgentMinder 4.2 asks for about 19 GiB of memory; two workers were full
  at 4.1.2. The
  workers have a 50Gi volume for containerd, because AgentMinder's
  images fill the node's own disk.

The outputs are `cloud_admin_project`, `agentminder_namespace`, and
`agentminder_cluster_name`.

## Infra

`infra-vpc.tf`, `infra-namespace.tf`, and `infra-images.tf` make what the
cloud admin's infra services run on. The first is the VMware Salt server:
[../salt](../salt). See [decision 57](../../../docs/decisions.md).

- The VPC `infra-ans-cluster` (`infra-<region>`), with the private range
  `172.28.0.0/16`. The project `cloud-admin` owns it, so only that
  project's namespaces can use it. A VPCAttachment `infra-ans-cluster:default`
  connects it to the region's transit gateway and external IP block.
  The range must not overlap the Supervisor's Service CIDR,
  `172.29.0.0/16`; other VPCs may use the same range.
- A Supervisor Namespace `infra-xxxxx` in the project `cloud-admin`, on
  that VPC. It has room for the Salt server only: 8 CPU limit, 8Gi memory
  limit, 50Gi storage.
- The content library `infra-images`, attached to every namespace in the
  org, like `goad-images`. VCF Automation takes no ISO in a
  project-scoped library. A person seeds its items with scripts, because
  the installers are licensed and cannot be in git.

The outputs are `infra_namespace` and `infra_vpc_name`.

## Apply

```sh
cp terraform.tfvars.example terraform.tfvars   # secrets only; copy the team's if the demo is built
cp backend.hcl.example backend.hcl             # then put the state token in it
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

## Inputs

- `lab.auto.tfvars`, in git: `vcfa_url`, `allow_unverified_ssl`,
  `platform_engineer_group`, and `platform_engineer_automation_user`.
  `org_name` (default `goad`), `cloud_admin_username` (default
  `cloud-admin`), and `platform_engineer_project` (default
  `default-project`) have defaults.
- `lab.auto.tfvars` also holds what `terraform/cloud-admin/org` gave the
  org: `region_name`, `zone_name`, `vpc_name`, and `storage_class_name`.
  `service_engine_group_name` (default `goad-se-group`),
  `cloud_admin_project` (default `cloud-admin`), and
  `agentminder_cluster` (name, version, cluster class, VM classes, worker
  count, containerd disk) have defaults. The VM classes must be among
  the org's.
- `terraform.tfvars`, not in git: `cloud_admin_password`. It is the same
  value as in `terraform/cloud-admin/org`. Copy the team's file.

Login is user and password, as `cloud-admin`. State is remote: see
"Terraform state" in the top-level README.
