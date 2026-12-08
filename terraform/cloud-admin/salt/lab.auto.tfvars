# Lab values for the cloud admin's Salt root. Not secret, and the same for
# everyone, so they are in git. Terraform loads this file by itself.
#
# Secrets are not here. They are in terraform.tfvars, which git ignores:
# see terraform.tfvars.example.

vcfa_url = "https://auto.gpu.set.lab"
avi_url  = "https://avi.gpu.set.lab"

allow_unverified_ssl = true

salt_hostname        = "salt.goad.gpu.set.lab"
salt_installer_image = "salt-installer-8.18.4"
storage_class_name   = "mgmt-cl01-optimal-datastore-default-policy-autoraid"
