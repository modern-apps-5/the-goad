# The cloud admin's own content library, for what only infra namespaces
# may see: the VMware Salt installer, which is licensed software. Unlike
# the platform engineer's goad-images, it is not attached to every
# namespace: auto_attach is off, so VM Service sees it only in the
# namespaces that name it, the infra namespace in infra-namespace.tf.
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
  auto_attach       = false
  delete_recursive  = true
}
