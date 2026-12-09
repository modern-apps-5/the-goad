# --- VCF Automation login ---

variable "vcfa_url" {
  type        = string
  description = "VCF Automation URL, for example https://vcfa.lab.example"
}

variable "org_name" {
  type        = string
  description = "Org the cloud admin created. Output org_name of terraform/cloud-admin."
  default     = "goad"
}

variable "vcfa_api_token" {
  type        = string
  description = "VCF Automation API token of the platform engineer's AD service account (platform_engineer_automation_user in terraform/cloud-admin/org-config). Made by hand in the portal: User Preferences, API Tokens."
  sensitive   = true
}

variable "allow_unverified_ssl" {
  type        = bool
  description = "Skip TLS verification for the VCF Automation endpoint."
  default     = false
}

# --- What the cloud admin gave the org ---

variable "region_name" {
  type        = string
  description = "Region to place the VPC and namespaces in."
}

variable "zone_name" {
  type        = string
  description = "Region zone to place namespaces in."
}

variable "storage_class_name" {
  type        = string
  description = "Storage class for namespaces, by its Kubernetes name."
}

variable "service_engine_group_name" {
  type        = string
  description = "Name of the org's Avi Service Engine Group. terraform/cloud-admin/org-config creates it."
  default     = "goad-se-group"
}

# --- Project and VPC ---

variable "project_name" {
  type        = string
  description = "Existing project that holds the namespaces."
  default     = "default-project"
}

variable "vpc_name" {
  type        = string
  description = "Existing VPC for the namespaces. The org's default VPC is named default-<region>."
}

# --- Namespaces ---

variable "namespaces" {
  type = map(object({
    description        = string
    class_name         = optional(string, "small")
    cpu_limit          = string
    cpu_reservation    = optional(string, "0M")
    memory_limit       = string
    memory_reservation = optional(string, "0Mi")
    storage_limit      = string
  }))
  description = "Supervisor Namespaces, keyed by name prefix. VCF Automation adds a suffix to each name."
  default = {
    # Argo CD.
    platform = {
      description   = "GOAD platform services. Managed by terraform/platform-engineer."
      cpu_limit     = "10000M"
      memory_limit  = "16Gi"
      storage_limit = "50Gi"
    }
    # Private AI Services, its models, and the DSM databases.
    #
    # Private AI Services runs as vSphere Pods, and a vSphere Pod's CPU and
    # memory requests are reservations. With no reservation here its pods
    # stay Pending. Broadcom recommends at least 5 GHz. The org's region
    # quota must allow this much reservation: see terraform/cloud-admin.
    private-ai = {
      description        = "GOAD Private AI Services and databases. Managed by terraform/platform-engineer."
      cpu_limit          = "80000M"
      cpu_reservation    = "15000M"
      memory_limit       = "256Gi"
      memory_reservation = "16Gi"
      storage_limit      = "500Gi"
    }
    # The shop's users VM, its DSM catalog, and the VKS cluster for its
    # containers. Best-effort VMs, so this namespace has no reservation.
    #
    # The cluster in gitops/music-store/cluster.yaml is three
    # best-effort-medium nodes (2 CPU, 8 GiB each), and the users VM is one
    # more VM. The storage limit leaves the org's region quota room
    # for the other namespaces.
    music-store = {
      description   = "GOAD music store: users VM, catalog database, and VKS cluster. Managed by terraform/platform-engineer."
      cpu_limit     = "40000M"
      memory_limit  = "48Gi"
      storage_limit = "150Gi"
    }
    # The platform's own tools cluster: Zammad, Grafana and Prometheus for
    # the incident demo, apart from the clusters they watch. The cluster in
    # gitops/platform-tools/cluster.yaml is one best-effort-medium control
    # plane and one best-effort-large worker.
    platform-tools = {
      description   = "GOAD platform tools: the VKS cluster for Zammad, Grafana and Prometheus. Managed by terraform/platform-engineer."
      cpu_limit     = "20000M"
      memory_limit  = "32Gi"
      storage_limit = "150Gi"
    }
    # kagent and its Agent Substrate sandboxes (decision 56). The cluster in
    # gitops/agents/cluster.yaml is one best-effort-medium control plane and
    # two best-effort-large workers. The addon's volumes are two 10Gi
    # databases and 20Gi of sandbox snapshots.
    agents = {
      description   = "GOAD agents: the VKS cluster for kagent and its sandboxes. Managed by terraform/platform-engineer."
      cpu_limit     = "20000M"
      memory_limit  = "48Gi"
      storage_limit = "200Gi"
    }
  }

  validation {
    condition     = contains(keys(var.namespaces), "platform") && contains(keys(var.namespaces), "private-ai")
    error_message = "namespaces must include \"platform\" and \"private-ai\". Terraform applies objects in both."
  }
}

# --- GitOps ---

variable "gitops_repo" {
  type = object({
    url      = string
    revision = optional(string, "main")
  })
  description = "Git repository Argo CD syncs gitops/ from. An SSH URL when a deploy key is used."
  default = {
    url = "git@github.com:modern-apps-5/the-goad.git"
  }
}

variable "gitops_repo_ssh_key_file" {
  type        = string
  description = "Path to the private half of a read-only deploy key for gitops_repo. Null for a public repository."
  default     = null
}

# --- VM images ---

variable "content_library_storage_policy" {
  type        = string
  description = "Storage policy for the org's content library, by its name in vCenter, not its Kubernetes name. The region quota of the org must include it."
}

variable "ubuntu_image" {
  type = object({
    name = optional(string, "ubuntu-24.04-cloud")
    url  = optional(string, "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.ova")
  })
  description = "The Ubuntu image in the org's content library. name is the imageName of the users VM in gitops/music-store/users-vm.yaml."
  default     = {}
}

# --- Private AI Services ---

variable "pais_admin_password_hash" {
  type        = string
  description = "SHA-512 crypt hash of the password for the Private AI Services user admin. Make one with: openssl passwd -6. Null skips the Secret."
  sensitive   = true
  default     = null
}

variable "goad_ca_key" {
  type        = string
  description = "PEM private key of the GOAD CA, which signs the Private AI Services certificate. GitHub secret GOAD_CA_KEY, made by scripts/goad-ca.sh; the certificate is gitops/private-ai/goad-ca.crt. Null or empty skips the Secret goad-ca."
  sensitive   = true
  default     = null
}

# --- Music store secrets (decision 38) ---

variable "music_store_salt_autosign_token" {
  type        = string
  description = "The Salt master's autosign token, for the users VM's minion. GitHub secret SALT_AUTOSIGN_TOKEN, the same value as salt_autosign_token in terraform/cloud-admin/salt. Terraform writes it to Secret Store as the KeyValueSecret music-store-salt, which the vault injector puts on a disk of the VM music-users. Null or empty skips the KeyValueSecret."
  sensitive   = true
  default     = null
}

variable "music_store_db_password" {
  type        = string
  description = "Password of the catalog user music_user. GitHub secret MUSIC_STORE_DB_PASSWORD. Terraform writes it to Secret Store; catalog-init and ESO read it from there. Null or empty skips the KV."
  sensitive   = true
  default     = null
}

variable "music_store_chat_api_key" {
  type        = string
  description = "API key the shop's chat uses for the Private AI model. GitHub secret MUSIC_STORE_CHAT_API_KEY. Null or empty skips the KV."
  sensitive   = true
  default     = null
}

variable "music_store_chat" {
  type = object({
    base_url = string
    model    = string
  })
  description = "The model the shop's chat calls: the Private AI Services OpenAI-compatible URL and the model name. Not secret; stored in the same KV as the API key."
}

# --- Platform tools secrets (decision 42) ---

variable "incident_grafana_admin_password" {
  type        = string
  description = "Password of Grafana's admin user on the platform tools cluster. GitHub secret INCIDENT_GRAFANA_ADMIN_PASSWORD; tanzu-apps.yml sets the same value in the orchestrator's env. Null or empty skips the KV."
  sensitive   = true
  default     = null
}

variable "incident_zammad_db_password" {
  type        = string
  description = "Password of Zammad's own Postgres. GitHub secret INCIDENT_ZAMMAD_DB_PASSWORD. Null or empty skips the KV."
  sensitive   = true
  default     = null
}

variable "incident_zammad_admin_password" {
  type        = string
  description = "Password of the Zammad admin user that Zammad's first start creates. GitHub secret INCIDENT_ZAMMAD_ADMIN_PASSWORD. Null or empty skips the KV."
  sensitive   = true
  default     = null
}

# --- Tanzu Platform: the incident apps' space and services (tanzu.tf) ---

variable "cf_api_url" {
  type        = string
  description = "CF API of the GOAD foundation."
  default     = "https://api.sys.goad.gpu.set.lab"
}

variable "cf_org_name" {
  type        = string
  description = "The org the incident apps' space is in. It exists already; this root only reads it."
  default     = "Goad"
}

variable "cf_apps_domain" {
  type        = string
  description = "The foundation's shared apps domain."
  default     = "apps.goad.gpu.set.lab"
}

variable "incident_qwen_api_key" {
  type        = string
  description = "Private AI Services API key of the incident agents, in the goad-qwen binding. GitHub secret INCIDENT_QWEN_API_KEY; tanzu-apps.yml sets the same value in the apps' env."
  sensitive   = true
}

variable "incident_k8s_api_server" {
  type        = string
  description = "Kubernetes API of the music store cluster, for metal-k8s-mcp. Not secret."
  default     = "https://10.47.7.81:6443"
}

variable "incident_k8s_token" {
  type        = string
  description = "Service account token metal-k8s-mcp reads the music store cluster with. GitHub secret INCIDENT_K8S_TOKEN."
  sensitive   = true
}

# --- The music store's image builds ---

variable "music_store_robot_username" {
  type        = string
  description = "Harbor robot account the music store's images are pushed with. terraform/cloud-admin/org makes it: its output music_store_registry."
  default     = "robot$music-store+builder"
}

variable "music_store_robot_secret" {
  type        = string
  description = "Secret of music_store_robot_username. GitHub secret MUSIC_STORE_HARBOR_ROBOT_SECRET, the same value terraform/cloud-admin/org sets on the robot. Empty skips the KV."
  sensitive   = true
  default     = ""
}

# --- The agents cluster's secrets (decision 56) ---

variable "kagent_qwen_api_key" {
  type        = string
  description = "kagent's own Private AI Services API token, for the ModelConfig qwen. GitHub secret KAGENT_QWEN_API_KEY. Null or empty skips the KV."
  sensitive   = true
  default     = null
}
