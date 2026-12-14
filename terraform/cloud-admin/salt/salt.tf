# The VMware Salt server: one VM Service VM with RaaS, the Salt master,
# PostgreSQL and Valkey, as Broadcom's single-node install lays them out.
# Broadcom supports a single node for demos and tests only.
#
# The VM is Rocky Linux 9.8 (scripts/rocky-image.sh), because the installer
# pins Rocky 9.8 builds of its packages. The installer itself is an ISO in
# the cloud admin's library infra-images (scripts/salt-installer-iso.sh),
# attached as a CD-ROM. cloud-init copies it off the CD-ROM, writes its
# settings and runs setup_single_node.sh, once.

# --- Credentials, made here and kept in state, as decision 20 does ---
#
# Except the Salt UI's root password, which people type: it is
# var.salt_root_password, the lab's admin password.

resource "random_password" "postgres" {
  length  = 24
  special = false
}

resource "random_password" "valkey" {
  length  = 24
  special = false
}

# The key RaaS encrypts its data with: 32 random bytes as hex, what
# "openssl rand -hex 32" gives.
resource "random_id" "eapi_key" {
  byte_length = 32
}

# Appended to the name of RaaS's database.
resource "random_uuid" "customer_id" {}


# --- The installer's settings ---

locals {
  # sse-installer/pillar/sse/sse_settings.yaml, for one standalone host:
  # every service on localhost. The servers are the minion ID
  # setup_single_node.sh gives the host.
  sse_settings = {
    servers = {
      pg_server    = "saltmaster"
      redis_server = "saltmaster"
      eapi_servers = ["saltmaster"]
      salt_masters = ["saltmaster"]
    }
    pg = {
      pg_endpoint    = "localhost"
      pg_port        = 5432
      pg_username    = "salteapi"
      pg_password    = random_password.postgres.result
      pg_hba_by_ip   = true
      pg_hba_by_fqdn = false
      pg_cert_cn     = "localhost"
      pg_cert_name   = "localhost"
    }
    redis = {
      redis_endpoint = "localhost"
      redis_port     = 6379
      redis_username = "saltredis"
      redis_password = random_password.valkey.result
    }
    eapi = {
      eapi_username = "root"
      # setup_single_node.sh sets it from --raas-root-password.
      eapi_password = ""
      # The Salt master reaches RaaS on the same host. Clients use
      # salt_hostname, through the load balancer.
      eapi_endpoint         = "localhost"
      eapi_ssl_enabled      = true
      eapi_ssl_validation   = false
      eapi_standalone       = true
      eapi_failover_master  = false
      eapi_key              = random_id.eapi_key.hex
      eapi_server_cert_cn   = "localhost"
      eapi_server_cert_name = "localhost"
    }
    ids = {
      customer_id = random_uuid.customer_id.result
      cluster_id  = "saltmaster_cluster_1"
    }
  }

  # The states come from git: gitfs reads salt/states on main of the-goad,
  # which is public, so the master needs no key. sseapi (the Salt UI's
  # file server) stays first, as Broadcom ships it. Salt merges master.d
  # in name order, so the name sorts after raas.conf, which sets
  # fileserver_backend too.
  #
  # GitPython, which ships with the master and runs the system git. Not
  # pygit2: the master stopped starting with pygit2 1.21 from salt-pip.
  # Not gitcli: in Salt 3008.5 it joins root to the path twice, so it
  # lists files but serves none.
  master_conf = yamlencode({
    fileserver_backend = ["sseapi", "roots", "gitfs"]
    gitfs_provider     = "gitpython"
    gitfs_remotes = [{
      (var.salt_states_repo.url) = [
        { root = var.salt_states_repo.root },
        { base = var.salt_states_repo.branch },
      ]
    }]
    autosign_grains_dir = "/etc/salt/autosign_grains"
  })

  cloud_config = {
    write_files = [
      {
        # The installer pins Rocky 9.8 (el9_8) builds of openssl, expat and
        # Valkey, and RaaS needs python3.14. The image's own repositories
        # follow the current 9.x, which already has newer openssl and expat,
        # so dnf uses the 9.8 vault instead.
        path        = "/etc/yum.repos.d/rocky-9.8-vault.repo"
        permissions = "0644"
        content     = <<-EOT
          [vault-baseos]
          name=Rocky Linux 9.8 BaseOS (vault)
          baseurl=https://dl.rockylinux.org/vault/rocky/9.8/BaseOS/$basearch/os/
          gpgcheck=1
          gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9
          [vault-appstream]
          name=Rocky Linux 9.8 AppStream (vault)
          baseurl=https://dl.rockylinux.org/vault/rocky/9.8/AppStream/$basearch/os/
          gpgcheck=1
          gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9
        EOT
      },
      {
        path        = "/etc/salt-install/sse_settings.yaml"
        permissions = "0600"
        content     = yamlencode(local.sse_settings)
      },
      {
        path        = "/etc/salt-install/raas-root-password"
        permissions = "0600"
        content     = var.salt_root_password
      },
      {
        path        = "/usr/local/sbin/install-salt"
        permissions = "0700"
        content     = <<-EOT
          #!/bin/bash
          # Installs VMware Salt from the installer CD-ROM. Runs once, from
          # cloud-init; the log is /var/log/install-salt.log.
          set -euo pipefail
          exec >>/var/log/install-salt.log 2>&1
          [ -f /var/lib/install-salt.done ] && exit 0
          # setup_single_node.sh calls tput.
          export TERM=dumb

          sed -i 's/^enabled=1/enabled=0/' /etc/yum.repos.d/rocky*.repo
          dnf -y install python3.14 glibc-langpack-en

          mkdir -p /mnt/salt-installer
          mount -o ro /dev/disk/by-label/SSE_INSTALLER /mnt/salt-installer
          rm -rf /opt/sse-installer
          cp -a /mnt/salt-installer/sse-installer /opt/
          umount /mnt/salt-installer

          install -m 0600 /etc/salt-install/sse_settings.yaml /opt/sse-installer/pillar/sse/sse_settings.yaml
          cd /opt/sse-installer
          ./setup_single_node.sh --raas-root-password "$(cat /etc/salt-install/raas-root-password)"

          rm -f /etc/salt-install/raas-root-password
          touch /var/lib/install-salt.done
        EOT
      },
      {
        path        = "/etc/salt-install/zz-goad.conf"
        permissions = "0644"
        content     = local.master_conf
      },
      {
        path        = "/etc/salt-install/goad_autosign"
        permissions = "0600"
        content     = var.salt_autosign_token
      },
      {
        path        = "/usr/local/sbin/configure-salt"
        permissions = "0700"
        content     = <<-EOT
          #!/bin/bash
          # Points the master at the states in git and turns on autosign by
          # grain. Runs on every cloud-init instance, after install-salt, so
          # a new instanceID applies a change to the master's settings. The
          # log is /var/log/configure-salt.log.
          set -euo pipefail
          exec >>/var/log/configure-salt.log 2>&1
          # install-salt removes it at install, but a new instance writes it again.
          rm -f /etc/salt-install/raas-root-password

          # GitPython runs the system git.
          dnf install -y git-core
          install -m 0644 /etc/salt-install/zz-goad.conf /etc/salt/master.d/zz-goad.conf
          install -d -m 0700 /etc/salt/autosign_grains
          install -m 0600 /etc/salt-install/goad_autosign /etc/salt/autosign_grains/goad_autosign
          # A cache made by another provider or remote fails gitfs at the
          # master's start. Salt's docs say to clear it when these change.
          systemctl stop salt-master
          rm -rf /var/cache/salt/master/gitfs
          systemctl start salt-master
        EOT
      },
    ]
    runcmd = [["/usr/local/sbin/install-salt"], ["/usr/local/sbin/configure-salt"]]
  }

  # cloud-init runs again only for a new instance ID. It follows the
  # master's settings, so a change to them runs configure-salt again at
  # the VM's next restart. install-salt does nothing the second time.
  salt_instance_id = "${var.salt_vm.name}-${substr(sha256(join("", [local.master_conf, var.salt_autosign_token])), 0, 12)}"
}

resource "kubectl_manifest" "salt_bootstrap" {
  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "Secret"
    metadata   = { name = "${var.salt_vm.name}-bootstrap", namespace = local.namespace }
    type       = "Opaque"
    stringData = {
      "user-data" = "#cloud-config\n${yamlencode(local.cloud_config)}"
    }
  })
}

# --- The VM ---

# A CD-ROM names its ISO by the VirtualMachineImage's resource name
# (vmi-...), not by its display name, so look it up.
data "kubernetes_resources" "images" {
  api_version = "vmoperator.vmware.com/v1alpha5"
  kind        = "VirtualMachineImage"
  namespace   = local.namespace
}

locals {
  installer_image = one([
    for image in data.kubernetes_resources.images.objects : image.metadata.name
    if try(image.status.name, "") == var.salt_installer_image
  ])
}

resource "kubectl_manifest" "salt_vm" {
  lifecycle {
    precondition {
      condition     = local.installer_image != null
      error_message = "No image ${var.salt_installer_image} in the namespace. Seed it with scripts/salt-installer-iso.sh."
    }
  }

  yaml_body = yamlencode({
    apiVersion = "vmoperator.vmware.com/v1alpha5"
    kind       = "VirtualMachine"
    metadata = {
      name      = var.salt_vm.name
      namespace = local.namespace
      labels    = { app = "salt-server" }
    }
    spec = {
      className = var.salt_vm.class
      imageName = var.salt_vm.image
      # VM Operator wants the guest OS named when a VM has a CD-ROM. Rocky
      # 9 is RHEL 9 to vSphere, as in scripts/rocky-image.sh's OVF.
      guestID      = "rhel9_64Guest"
      storageClass = var.storage_class_name
      powerState   = "PoweredOn"
      advanced = {
        bootDiskCapacity = var.salt_vm.boot_disk_size
      }
      hardware = {
        cdrom = [{
          name      = "installer"
          image     = { kind = "VirtualMachineImage", name = local.installer_image }
          connected = true
        }]
      }
      bootstrap = {
        cloudInit = {
          instanceID     = local.salt_instance_id
          rawCloudConfig = { name = "${var.salt_vm.name}-bootstrap", key = "user-data" }
        }
      }
    }
  })

  # The image and the installer are read once, at create. A later change to
  # the installer's settings does not reinstall: replace the VM for that.
  # A change to the master's settings changes the instance ID, and applies
  # at the VM's next restart (README).
  depends_on = [kubectl_manifest.salt_bootstrap]
}

# --- The load balancer: the UI and API on 443, the Salt master on 4505
# (publish) and 4506 (return). One L4 address. An Avi Gateway cannot carry
# the master's ports: Avi refuses HTTP and TCP listeners on one Gateway,
# and tenants cannot create TCPRoutes. So the name is a static record on
# Avi's DNS virtual service (avi-dns.tf).

resource "kubectl_manifest" "salt_service" {
  yaml_body = yamlencode({
    apiVersion = "vmoperator.vmware.com/v1alpha5"
    kind       = "VirtualMachineService"
    metadata   = { name = var.salt_vm.name, namespace = local.namespace }
    spec = {
      type     = "LoadBalancer"
      selector = { app = "salt-server" }
      ports = [
        { name = "https", port = 443, protocol = "TCP", targetPort = 443 },
        { name = "salt-publish", port = 4505, protocol = "TCP", targetPort = 4505 },
        { name = "salt-return", port = 4506, protocol = "TCP", targetPort = 4506 },
      ]
    }
  })
}

# VM Operator makes a Service of the same name. Its address comes from
# Avi's pool, within a minute of the Service. kubectl_manifest's wait_for
# would watch, and VCF Automation does not let a tenant watch, so wait a
# fixed time instead, as org-config does for the Service Engine Group.
resource "time_sleep" "salt_service" {
  create_duration = "90s"

  depends_on = [kubectl_manifest.salt_service]
}

data "kubernetes_service_v1" "salt" {
  metadata {
    name      = var.salt_vm.name
    namespace = local.namespace
  }

  depends_on = [time_sleep.salt_service]
}

locals {
  salt_address = try(data.kubernetes_service_v1.salt.status[0].load_balancer[0].ingress[0].ip, null)
}
