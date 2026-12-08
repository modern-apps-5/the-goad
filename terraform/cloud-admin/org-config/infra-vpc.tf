# The cloud admin's own VPC, for the infrastructure services the cloud admin
# runs in the project cloud-admin: the VMware Salt server first. It keeps
# them off the org's default VPC, which the platform engineer's apps use.
#
# The VPC belongs to the project cloud-admin, so only that project's
# namespaces can use it. Its private range stays inside the VPC: other
# VPCs reach its services through load balancer addresses from the
# external IP block, not through the private range. 172.28.0.0/16 is not
# the default VPC's 172.30.0.0/16, so addresses in logs say which VPC they
# are in. 172.29.0.0/16 is taken: it is the Supervisor's Service CIDR, and
# vCenter refuses a namespace on a VPC that overlaps it. 172.31.0.0/16 is
# NSX's private transit gateway block.
locals {
  infra_vpc_name = "infra-${var.region_name}"
}

resource "kubectl_manifest" "infra_vpc" {
  provider = kubectl.org

  # NSX does not take a changed private range in place: make a new VPC.
  force_new         = true
  server_side_apply = true
  validate_schema   = false
  yaml_body = yamlencode({
    apiVersion = "vpc.nsx.vmware.com/v1alpha1"
    kind       = "VPC"
    metadata   = { name = local.infra_vpc_name }
    spec = {
      description             = "Cloud admin infrastructure services. Managed by terraform/cloud-admin/org-config."
      regionName              = var.region_name
      projectName             = kubectl_manifest.cloud_admin_project.name
      privateIPs              = [var.infra_vpc_private_cidr]
      loadBalancerVPCEndpoint = { enabled = true }
    }
  })
}

# Connects the VPC to the region's transit gateway and external IP block
# through the connectivity profile. Without it the VPC has no outbound
# route and no load balancer addresses. NSX names the attachment
# <vpc>:default.
resource "kubectl_manifest" "infra_vpc_attachment" {
  provider = kubectl.org

  server_side_apply = true
  validate_schema   = false
  yaml_body = yamlencode({
    apiVersion = "vpc.nsx.vmware.com/v1alpha1"
    kind       = "VPCAttachment"
    metadata   = { name = "${local.infra_vpc_name}:default" }
    spec = {
      regionName                 = var.region_name
      vpcName                    = local.infra_vpc_name
      vpcConnectivityProfileName = var.vpc_connectivity_profile_name
    }
  })

  depends_on = [kubectl_manifest.infra_vpc]

  lifecycle {
    replace_triggered_by = [kubectl_manifest.infra_vpc]
  }
}
