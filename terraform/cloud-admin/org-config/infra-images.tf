# The cloud admin's own content library, for the installers of the cloud
# admin's infra services: the Rocky image and the VMware Salt installer ISO.
# It is kept apart from the platform engineer's goad-images because the
# cloud admin's roots run first on a fresh deploy, before goad-images
# exists. Every namespace in the org sees it, like goad-images.
#
# It cannot be limited to the cloud admin's namespaces:
# - A namespace cannot name a library itself: VCF Automation refuses any
#   content source override on class small ("One or more content
#   libraries are not available"), even for goad-images.
# - A project-scoped library takes no ISO ("Invalid image type for project
#   content library"), with READ_ONLY or READ_WRITE.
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
}
