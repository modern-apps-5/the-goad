# The Salt server's name, salt_hostname, as a static A record on Avi's DNS
# virtual service, pointing at the load balancer's address.
#
# Avi DNS publishes names by itself only for Gateway HTTPRoutes, and a
# Gateway cannot carry the Salt master's TCP ports; a Supervisor L4 load
# balancer gets no name. The Avi provider cannot add one record either: it
# writes a whole virtual service, and avi-dns has static records nobody
# here manages. So TerraCurl adds and removes just this record with Avi's
# PATCH add and delete.
#
# The address is not pinned. The record follows whatever address Avi gives
# the load balancer: if it changes, the next apply replaces the record.

# Avi has basic authentication off. This login runs on every plan, apply
# and destroy, so the session is always fresh, as org-config does for VCF
# Automation.
data "http" "avi_login" {
  url      = "${trimsuffix(var.avi_url, "/")}/login"
  method   = "POST"
  insecure = var.allow_unverified_ssl
  request_headers = {
    "Content-Type" = "application/json"
  }
  request_body = jsonencode({ username = var.avi_username, password = var.avi_password })

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Avi login failed with status ${self.status_code}."
    }
  }
}

locals {
  avi_api = "${trimsuffix(var.avi_url, "/")}/api"
  # The login sets the cookies csrftoken and sessionid. Several Set-Cookie
  # headers come back joined in one value.
  avi_cookies = sensitive(join(" ", [
    for name, value in data.http.avi_login.response_headers : value if lower(name) == "set-cookie"
  ]))
  avi_csrf    = sensitive(regex("csrftoken=([^;]+)", local.avi_cookies)[0])
  avi_session = sensitive(regex("(?:^|[ ,])sessionid=([^;]+)", local.avi_cookies)[0])
  avi_version = jsondecode(data.http.avi_login.response_body).version.Version
  avi_headers = {
    "Cookie"        = "csrftoken=${local.avi_csrf}; sessionid=${local.avi_session}"
    "X-CSRFToken"   = local.avi_csrf
    "Referer"       = trimsuffix(var.avi_url, "/")
    "X-Avi-Version" = local.avi_version
    "X-Avi-Tenant"  = "admin"
    "Content-Type"  = "application/json"
  }
}

# default_headers are read from this block on every run. Headers set on a
# resource are read from state at destroy, and the session there has
# expired.
provider "terracurl" {
  default_headers = local.avi_headers
}

data "http" "avi_dns_virtual_service" {
  url             = "${local.avi_api}/virtualservice?name=${var.avi_dns_virtual_service}&fields=uuid"
  insecure        = var.allow_unverified_ssl
  request_headers = local.avi_headers

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && length(jsondecode(self.response_body).results) == 1
      error_message = "Avi has no virtual service ${var.avi_dns_virtual_service}."
    }
  }
}

locals {
  avi_dns_virtual_service_uuid = jsondecode(data.http.avi_dns_virtual_service.response_body).results[0].uuid

  # The record as Avi stores it, defaults included, so that the PATCH
  # delete on destroy matches the stored record.
  salt_dns_record = {
    fqdn                    = [var.salt_hostname]
    type                    = "DNS_RECORD_A"
    ip_address              = [{ ip_address = { addr = local.salt_address, type = "V4" } }]
    ttl                     = 300
    algorithm               = "DNS_RECORD_RESPONSE_ROUND_ROBIN"
    delegated               = false
    num_records_in_response = 0
    wildcard_match          = false
    description             = "VMware Salt server. Managed by terraform/cloud-admin/salt."
  }
}

# Replaces the record when the address changes.
resource "terraform_data" "salt_address" {
  input = local.salt_address
}

resource "terracurl_request" "salt_dns_record" {
  name            = "salt-dns-record"
  method          = "PATCH"
  url             = "${local.avi_api}/virtualservice/${local.avi_dns_virtual_service_uuid}"
  request_body    = jsonencode({ add = { static_dns_records = [local.salt_dns_record] } })
  response_codes  = ["200"]
  skip_tls_verify = var.allow_unverified_ssl

  # skip_destroy defaults to true. Without this line destroy sends nothing.
  skip_destroy            = false
  destroy_url             = "${local.avi_api}/virtualservice/${local.avi_dns_virtual_service_uuid}"
  destroy_method          = "PATCH"
  destroy_request_body    = jsonencode({ delete = { static_dns_records = [local.salt_dns_record] } })
  destroy_response_codes  = ["200"]
  destroy_skip_tls_verify = var.allow_unverified_ssl

  lifecycle {
    precondition {
      condition     = local.salt_address != null
      error_message = "The Salt load balancer has no address yet. Apply again in a minute."
    }
    replace_triggered_by = [terraform_data.salt_address]
  }
}
