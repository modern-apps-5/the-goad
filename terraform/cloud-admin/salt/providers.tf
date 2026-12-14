# The cloud admin's Salt stage puts the VMware Salt server in the infra
# namespace that terraform/cloud-admin/org-config made. It logs in to the
# org as the org's one local user, cloud-admin, and to Avi as an Avi
# administrator, for the server's DNS record (avi-dns.tf).
provider "vcfa" {
  url                  = var.vcfa_url
  org                  = var.org_name
  user                 = var.cloud_admin_username
  password             = var.cloud_admin_password
  allow_unverified_ssl = var.allow_unverified_ssl
}

# The project and namespace names, from org-config's state. The namespace
# name is generated, so nothing else knows it.
#
# The token of the shared Gitea user comes from TF_HTTP_PASSWORD, as for
# the workflow's own backend. A data source cannot read backend.hcl.
data "terraform_remote_state" "org_config" {
  backend = "http"
  config = {
    address                = "https://git.gpu.set.lab/api/packages/the-goad/terraform/state/goad-cloud-admin-org-config"
    username               = "goad-terraform"
    skip_cert_verification = true
  }
}

locals {
  project   = data.terraform_remote_state.org_config.outputs.cloud_admin_project
  namespace = data.terraform_remote_state.org_config.outputs.infra_namespace
}

# The Kubernetes API of the infra namespace, through VCF Automation.
data "vcfa_kubeconfig" "infra" {
  project_name              = local.project
  supervisor_namespace_name = local.namespace
}

provider "kubectl" {
  host             = data.vcfa_kubeconfig.infra.host
  token            = data.vcfa_kubeconfig.infra.token
  insecure         = data.vcfa_kubeconfig.infra.insecure_skip_tls_verify
  load_config_file = false
}

# For reads: the installer ISO's image name and the load balancer address.
provider "kubernetes" {
  host     = data.vcfa_kubeconfig.infra.host
  token    = data.vcfa_kubeconfig.infra.token
  insecure = data.vcfa_kubeconfig.infra.insecure_skip_tls_verify
}
