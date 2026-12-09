# --- VCF Automation login ---

variable "vcfa_url" {
  type        = string
  description = "VCF Automation URL, for example https://vcfa.lab.example"
}

variable "allow_unverified_ssl" {
  type        = bool
  description = "Skip TLS verification for VCF Automation and Avi."
  default     = false
}

variable "org_name" {
  type        = string
  description = "Org that terraform/cloud-admin/org created. Its output org_name."
  default     = "goad"
}

variable "cloud_admin_username" {
  type        = string
  description = "The org's one local user, an Organization Administrator. Output cloud_admin_username of terraform/cloud-admin/org."
  default     = "cloud-admin"
}

variable "cloud_admin_password" {
  type        = string
  description = "Password for cloud_admin_username. The team's shared password, the same as in terraform/cloud-admin/org."
  sensitive   = true
}

# --- Avi, for the DNS record ---

variable "avi_url" {
  type        = string
  description = "Avi Controller URL, for example https://avi.lab.example"
}

variable "avi_username" {
  type        = string
  description = "Avi administrator that adds the server's record to the DNS virtual service."
}

variable "avi_password" {
  type        = string
  description = "Password for avi_username."
  sensitive   = true
}

variable "salt_root_password" {
  description = "Password of the Salt UI's root user: the lab's admin password, as for vCenter. Set at install only: after a change, change it in the UI too, or replace the VM."
  type        = string
  sensitive   = true
}

variable "salt_autosign_token" {
  type        = string
  description = "The master accepts a minion's key by itself when the minion's grain goad_autosign holds this value (autosign_grains). GitHub secret SALT_AUTOSIGN_TOKEN, the same value as music_store_salt_autosign_token in terraform/platform-engineer. Applies at the salt VM's next restart."
  sensitive   = true
}

variable "avi_dns_virtual_service" {
  type        = string
  description = "Avi's DNS virtual service, which serves goad.gpu.set.lab. The record is a static record on it."
  default     = "avi-dns"
}

# --- The Salt server ---

variable "salt_hostname" {
  type        = string
  description = "Name of the Salt server: the UI on 443 and the Salt master on 4505 and 4506. Must be in a zone the Avi DNS virtual service serves."
}

variable "salt_vm" {
  type = object({
    name           = optional(string, "salt")
    class          = optional(string, "best-effort-small")
    image          = optional(string, "rocky-9.8-cloud")
    boot_disk_size = optional(string, "20Gi")
  })
  description = "The Salt server VM. The class must be among output vm_class_names of terraform/cloud-admin/org; RaaS needs at least two cores. image is the display name scripts/rocky-image.sh uploads to goad-images."
  default     = {}
}

variable "salt_installer_image" {
  type        = string
  description = "Display name of the installer ISO in infra-images, as scripts/salt-installer-iso.sh named it: salt-installer-<version>."
}

variable "storage_class_name" {
  type        = string
  description = "Storage class for the VM, by its Kubernetes name."
}

variable "salt_states_repo" {
  type = object({
    url    = optional(string, "https://github.com/modern-apps-5/the-goad.git")
    root   = optional(string, "salt/states")
    branch = optional(string, "main")
  })
  description = "The git repository gitfs serves states from. Public, so the master needs no credentials."
  default     = {}
}

variable "pygit2_version" {
  type        = string
  description = "pygit2, the gitfs provider, installed into the master's Python with salt-pip. Needs a wheel for that Python (3.14 in VMware Salt 8.18.4)."
  default     = "1.21.0"
}
