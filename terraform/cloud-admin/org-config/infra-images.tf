# The cloud admin's own content library, for what only the cloud admin's
# namespaces may see: the VMware Salt installer, which is licensed
# software. Unlike the platform engineer's goad-images, it is scoped to the
# project cloud-admin, so it attaches only to that project's namespaces.
#
# A namespace cannot name a library itself: VCF Automation refuses any
# content source override on class small ("One or more content libraries
# are not available"), even for goad-images. Project scope does the job.
#
# Terraform makes the library, not its items. A person seeds the installer
# ISO once per Salt release with scripts/salt-installer-iso.sh, because the
# installer comes from the Broadcom Support Portal and cannot be in git.

data "vcfa_org" "org" {
  name = var.org_name
}

data "vcfa_region" "region" {
  name = var.region_name
}

# A tenant reads the storage class by the storage policy's name, not by its
# Kubernetes name.
data "vcfa_storage_class" "infra_images" {
  region_id = data.vcfa_region.region.id
  name      = var.content_library_storage_policy
}

resource "vcfa_content_library" "infra_images" {
  org_id            = data.vcfa_org.org.id
  name              = "infra-images"
  description       = "Images and installers for the cloud admin's infra services. Managed by terraform/cloud-admin/org-config; items are seeded by scripts in scripts/."
  storage_class_ids = [data.vcfa_storage_class.infra_images.id]
  auto_attach       = true
  delete_recursive  = true

  is_project_scoped = true
  project_permissions {
    permissions = "READ_ONLY"
    # The API takes the project as a projectAssignment URN on the
    # project's Kubernetes uid.
    project_id = "urn:vcloud:projectAssignment:${kubectl_manifest.cloud_admin_project.uid}"
  }
}
