# The cloud admin's namespace for infrastructure services, in the project
# cloud-admin on the infra VPC (infra-vpc.tf). The VMware Salt server runs
# here first, from terraform/cloud-admin/salt; AgentMinder is meant to move
# here later from its own namespace in agentminder.tf.

resource "vcfa_supervisor_namespace" "infra" {
  name_prefix  = "infra"
  description  = "Cloud admin infrastructure services. Managed by terraform/cloud-admin/org-config."
  project_name = kubectl_manifest.cloud_admin_project.name
  region_name  = var.region_name
  vpc_name     = local.infra_vpc_name
  class_name   = "small"
  seg_name     = var.service_engine_group_name

  # Room for the Salt server only, which is lightly used: one VM of class
  # best-effort-small (2 vCPU, 4Gi; RaaS needs at least two cores) with a
  # 20Gi boot disk, and a little headroom to resize it. Raise these when
  # AgentMinder moves here. Best-effort VMs, so no reservation.
  storage_classes_class_config_overrides {
    name  = var.storage_class_name
    limit = "50Gi"
  }

  zones_class_config_overrides {
    name               = var.zone_name
    cpu_limit          = "8000M"
    cpu_reservation    = "0M"
    memory_limit       = "8Gi"
    memory_reservation = "0Mi"
  }

  # The Salt installer ISO. Images such as Rocky come from goad-images,
  # which every namespace gets by itself.
  content_sources_class_config_overrides {
    name = vcfa_content_library.infra_images.name
    type = "ContentLibrary"
  }

  depends_on = [time_sleep.service_engine_group, kubectl_manifest.infra_vpc_attachment]
}

# Read the generated name through a local value, as in
# terraform/platform-engineer: see decision 23.
locals {
  infra_namespace = vcfa_supervisor_namespace.infra.name
}
