# The contract with terraform/cloud-admin/agentminder and
# terraform/cloud-admin/salt, which read this root's state.

output "cloud_admin_project" {
  value = kubectl_manifest.cloud_admin_project.name
}

output "agentminder_namespace" {
  value = local.agentminder_namespace
}

output "agentminder_cluster_name" {
  value = vcfa_vks_cluster.agentminder.name
}

output "infra_namespace" {
  value = local.infra_namespace
}

output "infra_vpc_name" {
  value = local.infra_vpc_name
}
