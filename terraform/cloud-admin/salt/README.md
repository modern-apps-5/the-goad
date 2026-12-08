# Cloud admin: VMware Salt

A cloud admin Terraform root. It puts the VMware Salt server in the infra
namespace that [../org-config](../org-config) made. The server is one
Rocky Linux 9.8 VM. Apply `terraform/cloud-admin/org` and
`terraform/cloud-admin/org-config` first. The state is
`goad-cloud-admin-salt`.

It is a separate root because its providers need the infra namespace's
name. The name is generated, and it does not exist until `org-config` has
applied. See [decision 57](../../../docs/decisions.md).

| File | What it creates |
|---|---|
| `providers.tf` | Reads the state of `org-config`, gets the infra namespace's kubeconfig, and configures the Kubernetes providers with it. |
| `salt.tf` | The passwords, the bootstrap Secret, the VM, the VirtualMachineService, and the wait for the load balancer address. |
| `avi-dns.tf` | The static DNS record for `salt_hostname` on Avi's DNS virtual service. |
| `outputs.tf` | `salt_url`, `salt_master` and `salt_address`. |

## What it creates

- The passwords of RaaS, PostgreSQL, and Valkey, the encryption key of
  RaaS, and the customer ID. Terraform makes them and keeps them in
  state. Nobody types them.
- The Secret `salt-bootstrap`: the cloud-init file. It holds the
  installer's settings and a script that runs the install once.
- The VM `salt`, class `best-effort-small` (2 vCPU, 4Gi), with a 20Gi
  boot disk. RaaS needs at least two cores. The image is
  `rocky-9.8-cloud`. The installer ISO is a CD-ROM.
- The VirtualMachineService `salt`, a LoadBalancer for ports 443, 4505,
  and 4506.
- A static A record for `salt.goad.gpu.set.lab` on Avi's DNS virtual
  service. The record points at the load balancer's address.

Use `best-effort-medium` if the install runs out of memory. Change
`salt_vm.class`, and replace the VM.

## What must exist first

1. `terraform/cloud-admin/org` and `terraform/cloud-admin/org-config` are
   applied. `org-config` makes the infra namespace and the library
   `infra-images`.
2. The image `rocky-9.8-cloud` is in `infra-images`. Run
   `scripts/rocky-image.sh` once.
3. The installer ISO `salt-installer-8.18.4` is in `infra-images`.
   Download the installer tarball from the Broadcom Support Portal.
   Then run `scripts/salt-installer-iso.sh <tarball>` once.

Terraform does not make the image or the ISO. See decision 57.

## Apply

The remote state of `org-config` is read with the `http` backend. A data
source cannot read `backend.hcl`, so the token must also be in the
environment.

```sh
cp terraform.tfvars.example terraform.tfvars   # secrets only; copy the team's if the demo is built
cp backend.hcl.example backend.hcl             # then put the state token in it
export TF_HTTP_PASSWORD=<the same token>
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

The apply waits 90 seconds for the load balancer address. Then it adds
the DNS record. If the address is not there yet, apply again.

## Inputs

- `lab.auto.tfvars`, in git: `vcfa_url`, `avi_url`,
  `allow_unverified_ssl`, `salt_hostname`, `salt_installer_image`, and
  `storage_class_name`. `org_name` (default `goad`),
  `cloud_admin_username` (default `cloud-admin`), and `salt_vm` (name,
  class, image, boot disk) have defaults.
- `terraform.tfvars`, not in git: `cloud_admin_password`, the same value
  as in `terraform/cloud-admin/org`, and `avi_username` and
  `avi_password`, the login of an Avi administrator, and
  `salt_root_password`, the lab's admin password. Copy the team's
  file.

In GitHub the secrets are `CLOUD_ADMIN_PASSWORD`, `AVI_USERNAME`,
`AVI_PASSWORD`, and `SALT_ROOT_PASSWORD`, in the environment `lab`. The workflow sets
`TF_HTTP_PASSWORD` for you.

## Log in

Open `https://salt.goad.gpu.set.lab`. The user is `root`. The password
is the lab's admin password, as for vCenter: `salt_root_password`.

The certificate is self-signed. Minions use the name in `salt_master` as
their master, on ports 4505 and 4506.

## Check the install

The install runs once, from cloud-init, in the first minutes after the VM
starts. On the VM:

```sh
sudo tail -f /var/log/install-salt.log
ls /var/lib/install-salt.done    # exists when the install is finished
sudo ls -l /etc/raas/raas
```

Open `/etc/raas/raas`. It must not hold the bundle's sample password.
`setup_single_node.sh` sets the real one from the Secret. If the sample
password is still there, the install did not finish: read the log.

```sh
dig +short salt.goad.gpu.set.lab   # the same as: terraform output salt_address
```

## Licensing

A new install has a 14-day trial. For a license, put the license file in
`/etc/raas`. Its name ends in `_license`. The owner must be `raas:raas`.

```sh
sudo install -o raas -g raas -m 0600 <file>_license /etc/raas/
```

## Move to a new Salt release

1. Download the new installer tarball.
2. Run `scripts/salt-installer-iso.sh <tarball>`. It adds a new item to
   `infra-images`.
3. Change `salt_installer_image` in `lab.auto.tfvars`.
4. Replace the VM: `terraform apply -replace=kubectl_manifest.salt_vm`.
5. Delete the old ISO item in VCF Automation.

The install runs on the new VM only. Terraform does not move the data.
