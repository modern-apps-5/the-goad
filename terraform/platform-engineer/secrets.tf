# The music store's secrets, in Secret Store (decision 38).
#
# The values are GitHub repository secrets, passed to the workflow as
# TF_VAR_*, or terraform.tfvars on a machine. Terraform writes them as
# KeyValueSecrets in the music-store Supervisor Namespace, which stores
# them in OpenBao, not in etcd. Then:
# - catalog-init (gitops/music-store) reads music-store-catalog through the
#   Supervisor's vault injector, and sets it on the database role;
# - ESO in the VKS cluster reads both into Secrets for the shop
#   (gitops/music-store-platform, gitops/music-store-apps).
#
# The names start with the cluster name: the role Secret Store makes for
# the cluster reads only those. Argo CD must never own a KeyValueSecret:
# the API ignores label selectors, so a pruning tool deletes every KV in
# the namespace.
data "vcfa_kubeconfig" "music_store" {
  project_name              = var.project_name
  supervisor_namespace_name = local.namespace_names["music-store"]
}

provider "kubectl" {
  alias            = "music_store"
  host             = data.vcfa_kubeconfig.music_store.host
  token            = data.vcfa_kubeconfig.music_store.token
  insecure         = data.vcfa_kubeconfig.music_store.insecure_skip_tls_verify
  load_config_file = false
  lazy_load        = true
}

locals {
  music_store_kv = {
    catalog = "${local.music_store_cluster_name}-catalog"
    chat    = "${local.music_store_cluster_name}-chat"
    salt    = "${local.music_store_cluster_name}-salt"
  }
}

resource "kubectl_manifest" "music_store_catalog_kv" {
  count    = nonsensitive(try(length(var.music_store_db_password), 0) == 0) ? 0 : 1
  provider = kubectl.music_store

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  # The API never returns the values, so the live object cannot be
  # compared with them. A change to the variable still updates the KV.
  ignore_fields = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.music_store_kv.catalog
      namespace = local.namespace_names["music-store"]
    }
    spec = {
      name = local.music_store_kv.catalog
      data = [{ key = "password", value = var.music_store_db_password }]
    }
  })
}

resource "kubectl_manifest" "music_store_chat_kv" {
  count    = nonsensitive(try(length(var.music_store_chat_api_key), 0) == 0) ? 0 : 1
  provider = kubectl.music_store

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.music_store_kv.chat
      namespace = local.namespace_names["music-store"]
    }
    spec = {
      name = local.music_store_kv.chat
      data = [
        { key = "base-url", value = var.music_store_chat.base_url },
        { key = "model", value = var.music_store_chat.model },
        { key = "api-key", value = var.music_store_chat_api_key },
      ]
    }
  })
}

# The Salt master's autosign token, for the users VM's minion (decision
# 58). The same GitHub secret, SALT_AUTOSIGN_TOKEN, goes to the cloud
# admin's Salt root, which gives it to the master. The Supervisor's vault
# injector puts it on a disk attached to the VM music-users
# (gitops/music-store/users-vm.yaml).
resource "kubectl_manifest" "music_store_salt_kv" {
  count    = nonsensitive(try(length(var.music_store_salt_autosign_token), 0) == 0) ? 0 : 1
  provider = kubectl.music_store

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.music_store_kv.salt
      namespace = local.namespace_names["music-store"]
    }
    spec = {
      name = local.music_store_kv.salt
      data = [{ key = "autosign", value = var.music_store_salt_autosign_token }]
    }
  })
}

# --- The platform tools cluster's secrets (decision 42) ---
#
# Same path as the music store's: GitHub secret, Terraform, a KeyValueSecret
# in the platform-tools Supervisor Namespace, and ESO in the cluster
# (gitops/platform-tools-apps/external-secrets.yaml). The names start with
# the cluster name, for the same reason.
data "vcfa_kubeconfig" "platform_tools" {
  project_name              = var.project_name
  supervisor_namespace_name = local.namespace_names["platform-tools"]
}

provider "kubectl" {
  alias            = "platform_tools"
  host             = data.vcfa_kubeconfig.platform_tools.host
  token            = data.vcfa_kubeconfig.platform_tools.token
  insecure         = data.vcfa_kubeconfig.platform_tools.insecure_skip_tls_verify
  load_config_file = false
  lazy_load        = true
}

locals {
  platform_tools_kv = {
    grafana        = "${local.platform_tools_cluster_name}-grafana"
    zammad         = "${local.platform_tools_cluster_name}-zammad"
    qwen           = "${local.platform_tools_cluster_name}-qwen"
    harbor_push    = "${local.platform_tools_cluster_name}-harbor-push"
    git_deploy_key = "${local.platform_tools_cluster_name}-git-deploy-key"
  }
}

resource "kubectl_manifest" "platform_tools_grafana_kv" {
  count    = nonsensitive(try(length(var.incident_grafana_admin_password), 0) == 0) ? 0 : 1
  provider = kubectl.platform_tools

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.platform_tools_kv.grafana
      namespace = local.namespace_names["platform-tools"]
    }
    spec = {
      name = local.platform_tools_kv.grafana
      data = [{ key = "password", value = var.incident_grafana_admin_password }]
    }
  })
}

resource "kubectl_manifest" "platform_tools_zammad_kv" {
  count    = nonsensitive(try(length(var.incident_zammad_db_password), 0) == 0 || try(length(var.incident_zammad_admin_password), 0) == 0) ? 0 : 1
  provider = kubectl.platform_tools

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.platform_tools_kv.zammad
      namespace = local.namespace_names["platform-tools"]
    }
    spec = {
      name = local.platform_tools_kv.zammad
      data = [
        { key = "db-password", value = var.incident_zammad_db_password },
        { key = "admin-password", value = var.incident_zammad_admin_password },
      ]
    }
  })
}

# The blackbox exporter's Qwen check: the models URL and the key it sends.
# The URL is an address, so it is here and not in gitops/ (decision 21).
resource "kubectl_manifest" "platform_tools_qwen_kv" {
  provider = kubectl.platform_tools

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.platform_tools_kv.qwen
      namespace = local.namespace_names["platform-tools"]
    }
    spec = {
      name = local.platform_tools_kv.qwen
      data = [
        { key = "base-url", value = var.music_store_chat.base_url },
        { key = "api-key", value = var.incident_qwen_api_key },
      ]
    }
  })
}

# --- The music store's image builds (decision 48) ---
#
# Both are read by ESO in the namespace music-store-builds
# (gitops/platform-tools-builds).
#
# The push login of the Harbor robot account robot$music-store+builder.
# terraform/cloud-admin/org sets the same secret on the robot, from the
# same GitHub secret, MUSIC_STORE_HARBOR_ROBOT_SECRET (decision 47).
resource "kubectl_manifest" "platform_tools_harbor_push_kv" {
  count    = nonsensitive(try(length(var.music_store_robot_secret), 0) == 0) ? 0 : 1
  provider = kubectl.platform_tools

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.platform_tools_kv.harbor_push
      namespace = local.namespace_names["platform-tools"]
    }
    spec = {
      name = local.platform_tools_kv.harbor_push
      data = [
        { key = "username", value = var.music_store_robot_username },
        { key = "password", value = var.music_store_robot_secret },
      ]
    }
  })
}

# The read-only deploy key Argo CD reads the repository with (gitops.tf),
# for the Pipeline's clone.
#
# Base64, on one line: Secret Store does not escape a value when it
# writes it to OpenBao, so the key's newlines fail the write with
# "error parsing JSON". ESO decodes it (decodingStrategy in gitops.tf).
resource "kubectl_manifest" "platform_tools_git_deploy_key_kv" {
  count    = var.gitops_repo_ssh_key_file == null ? 0 : 1
  provider = kubectl.platform_tools

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.platform_tools_kv.git_deploy_key
      namespace = local.namespace_names["platform-tools"]
    }
    spec = {
      name = local.platform_tools_kv.git_deploy_key
      data = [{ key = "ssh-privatekey", value = base64encode(file(var.gitops_repo_ssh_key_file)) }]
    }
  })
}

# --- The agents cluster's secrets (decision 56) ---
#
# kagent's Private AI Services API token, its own and not shared with
# another app. ESO in the cluster copies it into the Secret qwen in the
# namespace kagent (gitops/agents-platform/model.yaml). The name starts
# with the cluster name, for the same reason as above.
data "vcfa_kubeconfig" "agents" {
  project_name              = var.project_name
  supervisor_namespace_name = local.namespace_names["agents"]
}

provider "kubectl" {
  alias            = "agents"
  host             = data.vcfa_kubeconfig.agents.host
  token            = data.vcfa_kubeconfig.agents.token
  insecure         = data.vcfa_kubeconfig.agents.insecure_skip_tls_verify
  load_config_file = false
  lazy_load        = true
}

locals {
  agents_kv = {
    qwen = "${local.agents_cluster_name}-qwen"
  }
}

resource "kubectl_manifest" "agents_qwen_kv" {
  count    = nonsensitive(try(length(var.kagent_qwen_api_key), 0) == 0) ? 0 : 1
  provider = kubectl.agents

  validate_schema  = false
  sensitive_fields = ["spec.data"]
  ignore_fields    = ["spec.data"]
  yaml_body = yamlencode({
    apiVersion = "secretstore.vmware.com/v1alpha1"
    kind       = "KeyValueSecret"
    metadata = {
      name      = local.agents_kv.qwen
      namespace = local.namespace_names["agents"]
    }
    spec = {
      name = local.agents_kv.qwen
      data = [{ key = "api-key", value = var.kagent_qwen_api_key }]
    }
  })
}
